package voicecall

import (
	"bytes"
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"testing"

	"mbanking-bpr/pkg/middleware"
	"mbanking-bpr/pkg/redis"

	"github.com/gin-gonic/gin"
)

// router wires the customer endpoints behind a stand-in for AuthMiddleware that sets the
// same context keys (user id and CIF from the token).
func router(h *Hub) *gin.Engine {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	r.Use(func(c *gin.Context) {
		if uid := c.GetHeader("X-Test-User"); uid != "" {
			c.Set(middleware.CtxUserID, uid)
			c.Set(middleware.CtxCIF, "CIF-"+uid)
		}
		c.Next()
	})
	r.POST("/start", h.CustomerStartCall)
	r.GET("/call/:id/poll", h.CustomerPoll)
	r.POST("/call/:id/end", h.CustomerEndCall)
	return r
}

func do(r *gin.Engine, method, path, user string, body interface{}) (int, map[string]interface{}) {
	var buf bytes.Buffer
	if body != nil {
		_ = json.NewEncoder(&buf).Encode(body)
	}
	req := httptest.NewRequest(method, path, &buf)
	req.Header.Set("Content-Type", "application/json")
	if user != "" {
		req.Header.Set("X-Test-User", user)
	}
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)
	var m map[string]interface{}
	_ = json.Unmarshal(w.Body.Bytes(), &m)
	return w.Code, m
}

func start(t *testing.T, r *gin.Engine, user string, extra map[string]interface{}) string {
	t.Helper()
	body := map[string]interface{}{"offer": map[string]string{"type": "offer", "sdp": "v=0"}}
	for k, v := range extra {
		body[k] = v
	}
	code, m := do(r, http.MethodPost, "/start", user, body)
	if code != http.StatusOK {
		t.Fatalf("start %s: %d %v", user, code, m)
	}
	return m["data"].(map[string]interface{})["call_id"].(string)
}

// BUG-01 / SEC-02: one customer's call must not end another customer's call, and a call is
// only reachable by its own caller.
func TestCustomerCallsAreIsolated(t *testing.T) {
	h := NewHub()
	r := router(h)

	callA := start(t, r, "user-a", nil)
	callB := start(t, r, "user-b", nil)

	if h.calls[callA].Status == "ENDED" {
		t.Fatal("panggilan nasabah A diakhiri oleh panggilan nasabah B")
	}
	if code, _ := do(r, http.MethodGet, "/call/"+callA+"/poll", "user-b", nil); code != http.StatusNotFound {
		t.Fatalf("nasabah B tidak boleh memantau panggilan A, got %d", code)
	}
	do(r, http.MethodPost, "/call/"+callA+"/end", "user-b", nil)
	if h.calls[callA].Status == "ENDED" {
		t.Fatal("nasabah B tidak boleh mengakhiri panggilan A")
	}
	if code, _ := do(r, http.MethodGet, "/call/"+callB+"/poll", "user-b", nil); code != http.StatusOK {
		t.Fatalf("nasabah B harus dapat memantau panggilannya sendiri, got %d", code)
	}

	// A second call by the same customer replaces the first one.
	callA2 := start(t, r, "user-a", nil)
	if h.calls[callA].Status != "ENDED" || h.calls[callA2].Status == "ENDED" {
		t.Fatal("panggilan baru nasabah A harus menggantikan panggilan lamanya")
	}
}

func TestCallerIdentityComesFromSession(t *testing.T) {
	h := NewHub()
	r := router(h)
	id := start(t, r, "user-a", map[string]interface{}{"customer_name": "Orang Lain", "customer_cif": "CIF-KORBAN"})
	sess := h.calls[id]
	if sess.CustomerCIF != "CIF-user-a" || sess.CustomerUserID != "user-a" {
		t.Fatalf("identitas penelepon harus dari sesi, got cif=%q uid=%q", sess.CustomerCIF, sess.CustomerUserID)
	}
	if strings.Contains(sess.CustomerName, "Orang Lain") {
		t.Fatal("nama penelepon dari klien tidak boleh dipakai")
	}
	if code, _ := do(r, http.MethodPost, "/start", "", map[string]interface{}{"offer": map[string]string{"sdp": "v=0"}}); code != http.StatusUnauthorized {
		t.Fatalf("tanpa sesi harus 401, got %d", code)
	}
}

func TestICECredentialsAreTimeLimited(t *testing.T) {
	h := NewHubWithConfig(nil, Config{TURNURL: "turn:turn.example:3478", TURNSharedSecret: strings.Repeat("s", 32), TURNPass: "statis"})
	servers := h.iceServers("user-a")
	if len(servers) != 1 || servers[0].Credential == "statis" || !strings.HasSuffix(servers[0].Username, ":user-a") {
		t.Fatalf("kredensial TURN harus sementara per peserta: %+v", servers)
	}
}

func TestIsWebM(t *testing.T) {
	webm := append([]byte{0x1A, 0x45, 0xDF, 0xA3, 0x9F, 0x42, 0x82, 0x84}, []byte("webm....")...)
	if !isWebM(webm) {
		t.Fatal("WebM valid ditolak")
	}
	if isWebM([]byte("<html><script>")) || isWebM([]byte{0x1A, 0x45, 0xDF, 0xA3, 'm', 'k', 'v'}) {
		t.Fatal("file bukan WebM diterima")
	}
}

// Two backend instances sharing one store (Redis in production): the customer reaches
// instance A, the CS officer instance B.
func TestCallStateIsSharedAcrossInstances(t *testing.T) {
	store := redis.NewMemoryClient()
	hubA := NewHubWithConfig(nil, Config{Shared: store})
	hubB := NewHubWithConfig(nil, Config{Shared: store})
	rA := router(hubA)

	callID := start(t, rA, "user-a", nil)

	gin.SetMode(gin.TestMode)
	rB := gin.New()
	rB.Use(func(c *gin.Context) {
		c.Set(middleware.CtxAdminID, "cs-1")
		c.Set(middleware.CtxAdminUsername, "cs.satu")
		c.Next()
	})
	rB.GET("/admin/calls", hubB.AdminListCalls)
	rB.POST("/admin/calls/:id/answer", hubB.AdminAnswerCall)

	req := httptest.NewRequest(http.MethodGet, "/admin/calls", nil)
	w := httptest.NewRecorder()
	rB.ServeHTTP(w, req)
	if !strings.Contains(w.Body.String(), callID) {
		t.Fatalf("instance B harus melihat panggilan dari instance A: %s", w.Body.String())
	}

	body, _ := json.Marshal(map[string]interface{}{"answer": map[string]string{"type": "answer", "sdp": "v=0 jawab"}})
	req = httptest.NewRequest(http.MethodPost, "/admin/calls/"+callID+"/answer", bytes.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	w = httptest.NewRecorder()
	rB.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("jawab di instance B gagal: %d %s", w.Code, w.Body.String())
	}

	code, m := do(rA, http.MethodGet, "/call/"+callID+"/poll", "user-a", nil)
	data, _ := m["data"].(map[string]interface{})
	if code != http.StatusOK || data["status"] != "ACTIVE" || data["answer"] == nil {
		t.Fatalf("nasabah di instance A harus menerima jawaban dari instance B: %d %v", code, m)
	}
}

// The distributed lock prevents lost updates when instances change the state at once.
func TestSharedStateNoLostUpdates(t *testing.T) {
	store := redis.NewMemoryClient()
	routers := []*gin.Engine{router(NewHubWithConfig(nil, Config{Shared: store})), router(NewHubWithConfig(nil, Config{Shared: store}))}
	const n = 20
	ids := make(chan string, n)
	var wg sync.WaitGroup
	for i := 0; i < n; i++ {
		wg.Add(1)
		go func(i int) {
			defer wg.Done()
			ids <- start(t, routers[i%2], fmt.Sprintf("user-%d", i), nil)
		}(i)
	}
	wg.Wait()
	close(ids)

	check := NewHubWithConfig(nil, Config{Shared: store})
	release, err := check.begin(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	defer release()
	for id := range ids {
		if s, ok := check.calls[id]; !ok || s.Status == "ENDED" {
			t.Fatalf("panggilan %s hilang atau terputus akibat update bersamaan", id)
		}
	}
}
