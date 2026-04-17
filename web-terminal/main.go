// web-terminal: 瀏覽器版 Claude Code 入口
// 流程：密碼登入 → HMAC cookie → WebSocket 連到 PTY 內的 claude
package main

import (
	"crypto/hmac"
	"crypto/sha256"
	"embed"
	"encoding/base64"
	"encoding/hex"
	"html/template"
	"log"
	"net/http"
	"os"
	"os/exec"
	"strconv"
	"strings"
	"sync"
	"time"

	"github.com/creack/pty"
	"github.com/gorilla/websocket"
	"golang.org/x/crypto/bcrypt"
)

//go:embed templates/*
var templatesFS embed.FS

const (
	cookieName   = "hfpw_auth"
	cookieMaxAge = 30 * 24 * time.Hour
	maxAttempts  = 5
	lockDuration = 5 * time.Minute
)

var (
	passwordHash []byte
	cookieSecret []byte
	cookieSecure bool
	shellCmd     string
	loginTmpl    *template.Template
	terminalTmpl *template.Template

	rlMu     sync.Mutex
	attempts = map[string]*attemptRec{}

	upgrader = websocket.Upgrader{
		ReadBufferSize:  4096,
		WriteBufferSize: 4096,
		// 同源策略：只接受同一個 host 的連線
		CheckOrigin: func(r *http.Request) bool {
			origin := r.Header.Get("Origin")
			if origin == "" {
				return true
			}
			return strings.HasSuffix(origin, r.Host) || strings.Contains(origin, r.Host)
		},
	}
)

type attemptRec struct {
	count       int
	lockedUntil time.Time
}

func main() {
	pass := os.Getenv("WEB_PASSWORD")
	if pass == "" || pass == "changeme" {
		log.Fatal("WEB_PASSWORD 未設定或仍為預設值，請先跑 scripts/setup.sh")
	}
	var err error
	passwordHash, err = bcrypt.GenerateFromPassword([]byte(pass), bcrypt.DefaultCost)
	if err != nil {
		log.Fatalf("bcrypt 失敗: %v", err)
	}

	secret := os.Getenv("WEB_COOKIE_SECRET")
	if len(secret) < 32 {
		log.Fatal("WEB_COOKIE_SECRET 長度需 >= 32")
	}
	cookieSecret = []byte(secret)

	cookieSecure = os.Getenv("COOKIE_SECURE") != "false"

	shellCmd = os.Getenv("SHELL_CMD")
	if shellCmd == "" {
		shellCmd = "claude"
	}

	loginTmpl = template.Must(template.ParseFS(templatesFS, "templates/login.html"))
	terminalTmpl = template.Must(template.ParseFS(templatesFS, "templates/terminal.html"))

	mux := http.NewServeMux()
	mux.HandleFunc("/login", handleLogin)
	mux.HandleFunc("/logout", handleLogout)
	mux.HandleFunc("/ws", handleWS)
	mux.HandleFunc("/", handleRoot)

	addr := os.Getenv("LISTEN")
	if addr == "" {
		addr = ":8080"
	}
	log.Printf("web-terminal listening on %s (secure cookie=%v, shell=%s)", addr, cookieSecure, shellCmd)
	log.Fatal(http.ListenAndServe(addr, mux))
}

// ---- cookie ----

func makeCookieValue(expiry time.Time) string {
	payload := strconv.FormatInt(expiry.Unix(), 10)
	mac := hmac.New(sha256.New, cookieSecret)
	mac.Write([]byte(payload))
	sig := hex.EncodeToString(mac.Sum(nil))
	return base64.RawURLEncoding.EncodeToString([]byte(payload)) + "." + sig
}

func verifyCookieValue(val string) bool {
	parts := strings.Split(val, ".")
	if len(parts) != 2 {
		return false
	}
	payloadBytes, err := base64.RawURLEncoding.DecodeString(parts[0])
	if err != nil {
		return false
	}
	mac := hmac.New(sha256.New, cookieSecret)
	mac.Write(payloadBytes)
	expectedSig := hex.EncodeToString(mac.Sum(nil))
	if !hmac.Equal([]byte(parts[1]), []byte(expectedSig)) {
		return false
	}
	exp, err := strconv.ParseInt(string(payloadBytes), 10, 64)
	if err != nil {
		return false
	}
	return time.Now().Unix() < exp
}

func isAuthed(r *http.Request) bool {
	c, err := r.Cookie(cookieName)
	if err != nil {
		return false
	}
	return verifyCookieValue(c.Value)
}

func setAuthCookie(w http.ResponseWriter) {
	expiry := time.Now().Add(cookieMaxAge)
	http.SetCookie(w, &http.Cookie{
		Name:     cookieName,
		Value:    makeCookieValue(expiry),
		Path:     "/",
		Expires:  expiry,
		HttpOnly: true,
		Secure:   cookieSecure,
		SameSite: http.SameSiteStrictMode,
	})
}

func clearAuthCookie(w http.ResponseWriter) {
	http.SetCookie(w, &http.Cookie{
		Name:     cookieName,
		Value:    "",
		Path:     "/",
		MaxAge:   -1,
		HttpOnly: true,
		Secure:   cookieSecure,
	})
}

// ---- rate limit ----

func clientIP(r *http.Request) string {
	if x := r.Header.Get("X-Forwarded-For"); x != "" {
		return strings.TrimSpace(strings.Split(x, ",")[0])
	}
	host := r.RemoteAddr
	if idx := strings.LastIndex(host, ":"); idx > 0 {
		host = host[:idx]
	}
	return host
}

func canAttempt(ip string) bool {
	rlMu.Lock()
	defer rlMu.Unlock()
	a, ok := attempts[ip]
	if !ok {
		return true
	}
	if !a.lockedUntil.IsZero() && time.Now().Before(a.lockedUntil) {
		return false
	}
	if !a.lockedUntil.IsZero() && time.Now().After(a.lockedUntil) {
		// 鎖定時間過了，重置
		delete(attempts, ip)
	}
	return true
}

func recordFailure(ip string) {
	rlMu.Lock()
	defer rlMu.Unlock()
	a, ok := attempts[ip]
	if !ok {
		a = &attemptRec{}
		attempts[ip] = a
	}
	a.count++
	if a.count >= maxAttempts {
		a.lockedUntil = time.Now().Add(lockDuration)
	}
}

func recordSuccess(ip string) {
	rlMu.Lock()
	defer rlMu.Unlock()
	delete(attempts, ip)
}

// ---- handlers ----

func handleRoot(w http.ResponseWriter, r *http.Request) {
	if r.URL.Path != "/" {
		http.NotFound(w, r)
		return
	}
	if !isAuthed(r) {
		_ = loginTmpl.Execute(w, map[string]any{"Error": ""})
		return
	}
	_ = terminalTmpl.Execute(w, nil)
}

func handleLogin(w http.ResponseWriter, r *http.Request) {
	if r.Method != http.MethodPost {
		http.Redirect(w, r, "/", http.StatusSeeOther)
		return
	}
	ip := clientIP(r)
	if !canAttempt(ip) {
		w.WriteHeader(http.StatusTooManyRequests)
		_ = loginTmpl.Execute(w, map[string]any{"Error": "失敗次數過多，請 5 分鐘後再試"})
		return
	}
	if err := r.ParseForm(); err != nil {
		http.Error(w, "bad request", http.StatusBadRequest)
		return
	}
	pass := r.FormValue("password")
	if bcrypt.CompareHashAndPassword(passwordHash, []byte(pass)) != nil {
		recordFailure(ip)
		w.WriteHeader(http.StatusUnauthorized)
		_ = loginTmpl.Execute(w, map[string]any{"Error": "密碼錯誤"})
		return
	}
	recordSuccess(ip)
	setAuthCookie(w)
	http.Redirect(w, r, "/", http.StatusSeeOther)
}

func handleLogout(w http.ResponseWriter, r *http.Request) {
	clearAuthCookie(w)
	http.Redirect(w, r, "/", http.StatusSeeOther)
}

// ---- websocket / pty ----

func handleWS(w http.ResponseWriter, r *http.Request) {
	if !isAuthed(r) {
		http.Error(w, "unauthorized", http.StatusUnauthorized)
		return
	}
	conn, err := upgrader.Upgrade(w, r, nil)
	if err != nil {
		log.Printf("ws upgrade: %v", err)
		return
	}
	defer conn.Close()

	cmd := exec.Command("/bin/bash", "-lc", shellCmd)
	cmd.Env = append(os.Environ(), "TERM=xterm-256color")
	ptmx, err := pty.Start(cmd)
	if err != nil {
		log.Printf("pty start: %v", err)
		_ = conn.WriteMessage(websocket.TextMessage, []byte("\r\n[啟動 shell 失敗: "+err.Error()+"]\r\n"))
		return
	}
	defer func() {
		_ = ptmx.Close()
		_ = cmd.Process.Kill()
		_, _ = cmd.Process.Wait()
	}()

	// PTY → WebSocket
	go func() {
		buf := make([]byte, 8192)
		for {
			n, err := ptmx.Read(buf)
			if n > 0 {
				if werr := conn.WriteMessage(websocket.BinaryMessage, buf[:n]); werr != nil {
					return
				}
			}
			if err != nil {
				_ = conn.WriteMessage(websocket.TextMessage, []byte("\r\n[shell 已結束]\r\n"))
				_ = conn.Close()
				return
			}
		}
	}()

	// WebSocket → PTY (含 resize 控制訊息)
	for {
		msgType, data, err := conn.ReadMessage()
		if err != nil {
			return
		}
		switch msgType {
		case websocket.BinaryMessage:
			// 純鍵盤輸入
			if _, werr := ptmx.Write(data); werr != nil {
				return
			}
		case websocket.TextMessage:
			// 控制訊息：第一個 byte 區分 'i' (input) / 'r' (resize: "rCOLS,ROWS")
			if len(data) == 0 {
				continue
			}
			switch data[0] {
			case 'i':
				if _, werr := ptmx.Write(data[1:]); werr != nil {
					return
				}
			case 'r':
				parts := strings.Split(string(data[1:]), ",")
				if len(parts) != 2 {
					continue
				}
				cols, _ := strconv.Atoi(parts[0])
				rows, _ := strconv.Atoi(parts[1])
				_ = pty.Setsize(ptmx, &pty.Winsize{Rows: uint16(rows), Cols: uint16(cols)})
			}
		}
	}
}

