package voicecall

import (
	"bytes"
	"context"
	"crypto/hmac"
	"crypto/sha1"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"

	"mbanking-bpr/internal/audit"
	"mbanking-bpr/pkg/logger"
	"mbanking-bpr/pkg/middleware"
	"mbanking-bpr/pkg/redis"
	"mbanking-bpr/pkg/response"

	"github.com/gin-gonic/gin"
	"github.com/google/uuid"
	"gorm.io/gorm"
)

type SDPPayload struct {
	Type string `json:"type"`
	SDP  string `json:"sdp"`
}

type ICECandidate struct {
	Candidate     string `json:"candidate"`
	SDPMid        string `json:"sdpMid"`
	SDPMLineIndex int    `json:"sdpMLineIndex"`
}

type ICEServer struct {
	URLs       []string `json:"urls"`
	Username   string   `json:"username,omitempty"`
	Credential string   `json:"credential,omitempty"`
}

// CsVoiceCallRecord persists multi-operator call history, notes, and audio recording path.
type CsVoiceCallRecord struct {
	ID              string     `gorm:"primaryKey;type:varchar(64)" json:"id"`
	CustomerUserID  string     `gorm:"index;type:varchar(64)" json:"customer_user_id"`
	CustomerName    string     `gorm:"type:varchar(150)" json:"customer_name"`
	CustomerCIF     string     `gorm:"type:varchar(64)" json:"customer_cif"`
	Status          string     `gorm:"index;type:varchar(24)" json:"status"`
	AnsweredByID    string     `gorm:"type:varchar(64)" json:"answered_by_id"`
	AnsweredByName  string     `gorm:"type:varchar(100)" json:"answered_by_name"`
	AnsweredByRole  string     `gorm:"type:varchar(40)" json:"answered_by_role"`
	ClosedByID      string     `gorm:"type:varchar(64)" json:"closed_by_id"`
	ClosedByName    string     `gorm:"type:varchar(100)" json:"closed_by_name"`
	ResolutionNote  string     `gorm:"type:text" json:"resolution_note"`
	RecordingPath   string     `gorm:"type:varchar(255)" json:"-"`
	HasRecording    bool       `gorm:"-" json:"has_recording"`
	DurationSeconds int        `json:"duration_seconds"`
	StartedAt       time.Time  `json:"started_at"`
	AnsweredAt      *time.Time `json:"answered_at,omitempty"`
	EndedAt         *time.Time `json:"ended_at,omitempty"`
	CreatedAt       time.Time  `json:"created_at"`
	UpdatedAt       time.Time  `json:"updated_at"`
}

func (CsVoiceCallRecord) TableName() string { return "cs_voice_calls" }

type CallSession struct {
	ID                 string         `json:"id"`
	CustomerUserID     string         `json:"customer_user_id"`
	CustomerName       string         `json:"customer_name"`
	CustomerCIF        string         `json:"customer_cif"`
	Status             string         `json:"status"` // RINGING, ACTIVE, ENDED
	AnsweredByID       string         `json:"answered_by_id,omitempty"`
	AnsweredByName     string         `json:"answered_by_name,omitempty"`
	AnsweredByRole     string         `json:"answered_by_role,omitempty"`
	ClosedByName       string         `json:"closed_by_name,omitempty"`
	ResolutionNote     string         `json:"resolution_note,omitempty"`
	RecordingPath      string         `json:"-"`
	HasRecording       bool           `json:"has_recording"`
	Offer              *SDPPayload    `json:"offer,omitempty"`
	Answer             *SDPPayload    `json:"answer,omitempty"`
	CustomerCandidates []ICECandidate `json:"-"`
	AgentCandidates    []ICECandidate `json:"-"`
	AnsweredAt         *time.Time     `json:"answered_at,omitempty"`
	EndedAt            *time.Time     `json:"ended_at,omitempty"`
	CreatedAt          time.Time      `json:"created_at"`
	UpdatedAt          time.Time      `json:"updated_at"`
}

// Config holds the deployment settings of the call hub (from config.Config / ENV).
type Config struct {
	// RecordingsDir must be writable by the service user and persisted (volume).
	RecordingsDir string
	STUNURLs      []string
	TURNURL       string
	// TURNSharedSecret enables time-limited TURN credentials per customer (coturn
	// "use-auth-secret"); the long-term TURNUser/TURNPass are only a fallback.
	TURNSharedSecret string
	TURNUser         string
	TURNPass         string
	TURNCredTTL      time.Duration
	// Shared keeps the live call state in Redis so several backend instances serve the same
	// calls (a customer and the CS officer may reach different instances). nil = state in
	// this process only (single instance / local development).
	Shared *redis.Client
}

// Hub manages multi-operator WebRTC signaling, FIFO queue, call logs, and recordings.
type Hub struct {
	mu    sync.RWMutex
	calls map[string]*CallSession
	db    *gorm.DB
	cfg   Config
}

const maxRecordingBytes = 20 * 1024 * 1024

const (
	sharedStateKey = "cscall:state"
	sharedLockKey  = "cscall:lock"
	sharedStateTTL = 6 * time.Hour
	sharedLockTTL  = 5 * time.Second
	sharedLockWait = 3 * time.Second
)

var errHubBusy = errors.New("call hub busy")

// sharedSession is the stored form of a call: unlike the API view it keeps the ICE
// candidates and the recording path.
type sharedSession struct {
	CallSession
	CustomerCandidates []ICECandidate `json:"customer_candidates"`
	AgentCandidates    []ICECandidate `json:"agent_candidates"`
	RecordingPath      string         `json:"recording_path"`
}

// begin opens a critical section over the call state. With a shared store it takes a
// distributed lock and loads the latest snapshot; release saves it back and unlocks. Every
// handler keeps its existing logic on h.calls in between.
func (h *Hub) begin(ctx context.Context) (func(), error) {
	if h.cfg.Shared == nil {
		h.mu.Lock()
		return h.mu.Unlock, nil
	}
	if err := h.acquireShared(ctx); err != nil {
		return nil, err
	}
	h.mu.Lock()
	if err := h.loadShared(ctx); err != nil {
		h.mu.Unlock()
		_ = h.cfg.Shared.Del(context.Background(), sharedLockKey)
		return nil, err
	}
	return func() {
		h.saveShared(context.Background())
		h.mu.Unlock()
		_ = h.cfg.Shared.Del(context.Background(), sharedLockKey)
	}, nil
}

func (h *Hub) acquireShared(ctx context.Context) error {
	deadline := time.Now().Add(sharedLockWait)
	for {
		n, err := h.cfg.Shared.IncrWithTTL(ctx, sharedLockKey, sharedLockTTL)
		if err != nil {
			return err
		}
		if n == 1 {
			return nil
		}
		if time.Now().After(deadline) {
			return errHubBusy
		}
		select {
		case <-ctx.Done():
			return ctx.Err()
		case <-time.After(25 * time.Millisecond):
		}
	}
}

func (h *Hub) loadShared(ctx context.Context) error {
	raw, err := h.cfg.Shared.Get(ctx, sharedStateKey)
	if err != nil {
		if errors.Is(err, redis.ErrNotFound) {
			h.calls = make(map[string]*CallSession)
			return nil
		}
		return err
	}
	stored := map[string]*sharedSession{}
	if err := json.Unmarshal(raw, &stored); err != nil {
		return err
	}
	calls := make(map[string]*CallSession, len(stored))
	for id, st := range stored {
		if st == nil {
			continue
		}
		sess := st.CallSession
		sess.CustomerCandidates = st.CustomerCandidates
		sess.AgentCandidates = st.AgentCandidates
		sess.RecordingPath = st.RecordingPath
		calls[id] = &sess
	}
	h.calls = calls
	return nil
}

func (h *Hub) saveShared(ctx context.Context) {
	stored := make(map[string]*sharedSession, len(h.calls))
	for id, sess := range h.calls {
		stored[id] = &sharedSession{CallSession: *sess, CustomerCandidates: sess.CustomerCandidates,
			AgentCandidates: sess.AgentCandidates, RecordingPath: sess.RecordingPath}
	}
	raw, err := json.Marshal(stored)
	if err == nil {
		err = h.cfg.Shared.Set(ctx, sharedStateKey, raw, sharedStateTTL)
	}
	if err != nil {
		logger.GetLogger().Error("Status panggilan CS gagal disimpan ke Redis", map[string]interface{}{"error": err.Error()})
	}
}

func busy(c *gin.Context) {
	response.Error(c, http.StatusServiceUnavailable, "Layanan panggilan sedang sibuk, silakan coba lagi", "BUSY", nil)
}

func NewHub() *Hub {
	return NewHubWithConfig(nil, Config{})
}

// NewHubWithDB keeps the previous constructor; the table is created by migration 0031
// (BUG-07: no runtime AutoMigrate, the application role has no DDL rights).
func NewHubWithDB(db *gorm.DB) *Hub {
	return NewHubWithConfig(db, Config{})
}

func NewHubWithConfig(db *gorm.DB, cfg Config) *Hub {
	if strings.TrimSpace(cfg.RecordingsDir) == "" {
		cfg.RecordingsDir = filepath.Join("storage", "call_recordings")
	}
	if cfg.TURNCredTTL <= 0 {
		cfg.TURNCredTTL = 2 * time.Hour
	}
	return &Hub{
		calls: make(map[string]*CallSession),
		db:    db,
		cfg:   cfg,
	}
}

// customerIdentity takes the caller from the authenticated session, never from the request
// body (BUG-01 / SEC-02): the CS operator must see who really calls.
func (h *Hub) customerIdentity(c *gin.Context) (uid, cif, name string) {
	uid = strings.TrimSpace(c.GetString(middleware.CtxUserID))
	cif = strings.TrimSpace(c.GetString(middleware.CtxCIF))
	if h.db != nil && uid != "" {
		var row struct {
			CIF      string
			FullName string
		}
		if err := h.db.WithContext(c.Request.Context()).Table("users").Select("cif, full_name").
			Where("id = ?", uid).Take(&row).Error; err == nil {
			if strings.TrimSpace(row.CIF) != "" {
				cif = strings.TrimSpace(row.CIF)
			}
			name = strings.TrimSpace(row.FullName)
		}
	}
	if name == "" {
		name = "Nasabah Bank DMB"
	}
	return uid, cif, name
}

// iceServers returns STUN/TURN servers for one participant. With a shared secret the TURN
// credential is time-limited and bound to the participant (SEC-13): a credential copied
// from one app cannot be reused as a permanent relay.
func (h *Hub) iceServers(participant string) []ICEServer {
	var servers []ICEServer
	if len(h.cfg.STUNURLs) > 0 {
		servers = append(servers, ICEServer{URLs: append([]string(nil), h.cfg.STUNURLs...)})
	}
	turnURL := strings.TrimSpace(h.cfg.TURNURL)
	if turnURL == "" {
		return servers
	}
	if secret := strings.TrimSpace(h.cfg.TURNSharedSecret); secret != "" {
		if participant == "" {
			participant = "anon"
		}
		username := fmt.Sprintf("%d:%s", time.Now().Add(h.cfg.TURNCredTTL).Unix(), participant)
		mac := hmac.New(sha1.New, []byte(secret))
		_, _ = mac.Write([]byte(username))
		servers = append(servers, ICEServer{
			URLs:       []string{turnURL},
			Username:   username,
			Credential: base64.StdEncoding.EncodeToString(mac.Sum(nil)),
		})
		return servers
	}
	servers = append(servers, ICEServer{URLs: []string{turnURL}, Username: h.cfg.TURNUser, Credential: h.cfg.TURNPass})
	return servers
}

func (h *Hub) persistRecord(sess *CallSession, closedByID string) {
	if h.db == nil || sess == nil {
		return
	}
	dur := 0
	if sess.AnsweredAt != nil && sess.EndedAt != nil {
		dur = int(sess.EndedAt.Sub(*sess.AnsweredAt).Seconds())
		if dur < 0 {
			dur = 0
		}
	}
	rec := CsVoiceCallRecord{
		ID:              sess.ID,
		CustomerUserID:  sess.CustomerUserID,
		CustomerName:    sess.CustomerName,
		CustomerCIF:     sess.CustomerCIF,
		Status:          sess.Status,
		AnsweredByID:    sess.AnsweredByID,
		AnsweredByName:  sess.AnsweredByName,
		AnsweredByRole:  sess.AnsweredByRole,
		ClosedByID:      closedByID,
		ClosedByName:    sess.ClosedByName,
		ResolutionNote:  sess.ResolutionNote,
		RecordingPath:   sess.RecordingPath,
		DurationSeconds: dur,
		StartedAt:       sess.CreatedAt,
		AnsweredAt:      sess.AnsweredAt,
		EndedAt:         sess.EndedAt,
		CreatedAt:       sess.CreatedAt,
		UpdatedAt:       sess.UpdatedAt,
	}
	_ = h.db.Save(&rec).Error
}

func (h *Hub) cleanupLocked() {
	cutoff := time.Now().Add(-2 * time.Hour)
	for id, c := range h.calls {
		if c.Status == "ENDED" && c.UpdatedAt.Before(cutoff) {
			delete(h.calls, id)
		}
	}
}

func (h *Hub) queuePositionLocked(target *CallSession) int {
	if target == nil || target.Status != "RINGING" {
		return 0
	}
	pos := 1
	for _, other := range h.calls {
		if other.ID != target.ID && other.Status == "RINGING" && other.CreatedAt.Before(target.CreatedAt) {
			pos++
		}
	}
	return pos
}

// CustomerICEServers: GET /api/v1/cs/call/ice-servers
func (h *Hub) CustomerICEServers(c *gin.Context) {
	response.Success(c, "Konfigurasi ICE", gin.H{
		"ice_servers": h.iceServers(c.GetString(middleware.CtxUserID)),
	})
}

// CustomerStartCall: POST /api/v1/cs/call/start
func (h *Hub) CustomerStartCall(c *gin.Context) {
	// customer_name / customer_cif sent by older app versions are ignored (SEC-02).
	var req struct {
		Offer SDPPayload `json:"offer" binding:"required"`
	}
	if err := c.ShouldBindJSON(&req); err != nil || strings.TrimSpace(req.Offer.SDP) == "" {
		response.BadRequest(c, "offer SDP wajib diisi", nil)
		return
	}
	uid, cif, name := h.customerIdentity(c)
	if uid == "" {
		response.Unauthorized(c, response.CodeUnauthorized, "Sesi nasabah tidak ditemukan")
		return
	}

	now := time.Now()
	sess := &CallSession{
		ID:             uuid.NewString(),
		CustomerUserID: uid,
		CustomerName:   name,
		CustomerCIF:    cif,
		Status:         "RINGING",
		Offer:          &req.Offer,
		CreatedAt:      now,
		UpdatedAt:      now,
	}

	release, err := h.begin(c.Request.Context())
	if err != nil {
		busy(c)
		return
	}
	h.cleanupLocked()
	for _, old := range h.calls {
		if old.CustomerUserID == uid && old.Status != "ENDED" {
			old.Status = "ENDED"
			old.ClosedByName = "Nasabah (Panggilan Baru)"
			old.EndedAt = &now
			old.UpdatedAt = now
			h.persistRecord(old, uid)
		}
	}
	h.calls[sess.ID] = sess
	qPos := h.queuePositionLocked(sess)
	h.persistRecord(sess, "")
	release()

	response.Success(c, "Panggilan CS dimulai", gin.H{
		"call_id":        sess.ID,
		"status":         sess.Status,
		"queue_position": qPos,
		"ice_servers":    h.iceServers(uid),
	})
}

// CustomerAddCandidate: POST /api/v1/cs/call/:id/candidate
func (h *Hub) CustomerAddCandidate(c *gin.Context) {
	id := c.Param("id")
	uid := c.GetString(middleware.CtxUserID)
	var cand ICECandidate
	if err := c.ShouldBindJSON(&cand); err != nil || strings.TrimSpace(cand.Candidate) == "" {
		response.BadRequest(c, "ICE candidate tidak valid", nil)
		return
	}
	release, err := h.begin(c.Request.Context())
	if err != nil {
		busy(c)
		return
	}
	defer release()
	sess, ok := h.calls[id]
	if !ok || uid == "" || sess.CustomerUserID != uid {
		response.Error(c, http.StatusNotFound, "panggilan tidak ditemukan", "", nil)
		return
	}
	sess.CustomerCandidates = append(sess.CustomerCandidates, cand)
	sess.UpdatedAt = time.Now()
	response.Success(c, "Candidate diterima", gin.H{"ok": true})
}

// CustomerPoll: GET /api/v1/cs/call/:id/poll?since=0
func (h *Hub) CustomerPoll(c *gin.Context) {
	id := c.Param("id")
	uid := c.GetString(middleware.CtxUserID)
	since, _ := strconv.Atoi(c.DefaultQuery("since", "0"))
	if since < 0 {
		since = 0
	}

	release, err := h.begin(c.Request.Context())
	if err != nil {
		busy(c)
		return
	}
	defer release()
	sess, ok := h.calls[id]
	if !ok || uid == "" || sess.CustomerUserID != uid {
		response.Error(c, http.StatusNotFound, "panggilan tidak ditemukan", "", nil)
		return
	}
	var newCands []ICECandidate
	if since < len(sess.AgentCandidates) {
		newCands = append(newCands, sess.AgentCandidates[since:]...)
	}
	response.Success(c, "Status panggilan", gin.H{
		"status":         sess.Status,
		"queue_position": h.queuePositionLocked(sess),
		"answer":         sess.Answer,
		"candidates":     newCands,
		"next_idx":       len(sess.AgentCandidates),
	})
}

// CustomerEndCall: POST /api/v1/cs/call/:id/end
func (h *Hub) CustomerEndCall(c *gin.Context) {
	id := c.Param("id")
	uid := c.GetString(middleware.CtxUserID)
	now := time.Now()
	release, err := h.begin(c.Request.Context())
	if err != nil {
		busy(c)
		return
	}
	defer release()
	sess, ok := h.calls[id]
	if ok && uid != "" && sess.CustomerUserID == uid && sess.Status != "ENDED" {
		sess.Status = "ENDED"
		sess.ClosedByName = "Nasabah"
		sess.EndedAt = &now
		sess.UpdatedAt = now
		h.persistRecord(sess, uid)
	}
	response.Success(c, "Panggilan diakhiri", gin.H{"ok": true})
}

// AdminListCalls: GET /api/v1/admin/cs/calls
func (h *Hub) AdminListCalls(c *gin.Context) {
	release, err := h.begin(c.Request.Context())
	if err != nil {
		busy(c)
		return
	}
	defer release()
	out := make([]*CallSession, 0)
	for _, sess := range h.calls {
		if sess.Status == "RINGING" || sess.Status == "ACTIVE" {
			out = append(out, sess)
		}
	}
	sort.Slice(out, func(i, j int) bool {
		if out[i].Status != out[j].Status {
			return out[i].Status == "ACTIVE"
		}
		return out[i].CreatedAt.Before(out[j].CreatedAt)
	})
	c.JSON(http.StatusOK, gin.H{
		"calls":       out,
		"ice_servers": h.iceServers("cs-" + c.GetString(middleware.CtxAdminID)),
	})
}

// AdminAnswerCall: POST /api/v1/admin/cs/calls/:id/answer
func (h *Hub) AdminAnswerCall(c *gin.Context) {
	id := c.Param("id")
	var req struct {
		Answer SDPPayload `json:"answer" binding:"required"`
	}
	if err := c.ShouldBindJSON(&req); err != nil || strings.TrimSpace(req.Answer.SDP) == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "answer SDP wajib diisi"})
		return
	}

	adminID := c.GetString(middleware.CtxAdminID)
	adminName := strings.TrimSpace(c.GetString(middleware.CtxAdminUsername))
	adminRole := strings.TrimSpace(c.GetString(middleware.CtxAdminRole))
	if adminName == "" {
		adminName = "Operator CS"
	}

	release, err := h.begin(c.Request.Context())
	if err != nil {
		busy(c)
		return
	}
	defer release()
	sess, ok := h.calls[id]
	if !ok || sess.Status == "ENDED" {
		c.JSON(http.StatusNotFound, gin.H{"error": "panggilan sudah berakhir atau tidak ditemukan"})
		return
	}
	if sess.Status == "ACTIVE" {
		c.JSON(http.StatusConflict, gin.H{
			"error": fmt.Sprintf("panggilan sudah diangkat oleh operator lain (%s)", sess.AnsweredByName),
		})
		return
	}

	now := time.Now()
	sess.Answer = &req.Answer
	sess.Status = "ACTIVE"
	sess.AnsweredByID = adminID
	sess.AnsweredByName = adminName
	sess.AnsweredByRole = adminRole
	sess.AnsweredAt = &now
	sess.UpdatedAt = now
	h.persistRecord(sess, "")

	c.JSON(http.StatusOK, gin.H{
		"ok":               true,
		"status":           sess.Status,
		"answered_by_name": sess.AnsweredByName,
	})
}

// AdminAddCandidate: POST /api/v1/admin/cs/calls/:id/candidate
func (h *Hub) AdminAddCandidate(c *gin.Context) {
	id := c.Param("id")
	var cand ICECandidate
	if err := c.ShouldBindJSON(&cand); err != nil || strings.TrimSpace(cand.Candidate) == "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "ICE candidate tidak valid"})
		return
	}
	release, err := h.begin(c.Request.Context())
	if err != nil {
		busy(c)
		return
	}
	defer release()
	sess, ok := h.calls[id]
	if !ok {
		c.JSON(http.StatusNotFound, gin.H{"error": "panggilan tidak ditemukan"})
		return
	}
	sess.AgentCandidates = append(sess.AgentCandidates, cand)
	sess.UpdatedAt = time.Now()
	response.Success(c, "Panggilan diakhiri", gin.H{"ok": true})
}

// AdminPoll: GET /api/v1/admin/cs/calls/:id/poll?since=0
func (h *Hub) AdminPoll(c *gin.Context) {
	id := c.Param("id")
	since, _ := strconv.Atoi(c.DefaultQuery("since", "0"))
	if since < 0 {
		since = 0
	}
	release, err := h.begin(c.Request.Context())
	if err != nil {
		busy(c)
		return
	}
	defer release()
	sess, ok := h.calls[id]
	if !ok {
		c.JSON(http.StatusNotFound, gin.H{"error": "panggilan tidak ditemukan"})
		return
	}
	var newCands []ICECandidate
	if since < len(sess.CustomerCandidates) {
		newCands = append(newCands, sess.CustomerCandidates[since:]...)
	}
	c.JSON(http.StatusOK, gin.H{
		"status":           sess.Status,
		"answered_by_name": sess.AnsweredByName,
		"offer":            sess.Offer,
		"candidates":       newCands,
		"next_idx":         len(sess.CustomerCandidates),
	})
}

// AdminEndCall: POST /api/v1/admin/cs/calls/:id/end
func (h *Hub) AdminEndCall(c *gin.Context) {
	id := c.Param("id")
	var req struct {
		ResolutionNote string `json:"resolution_note"`
	}
	_ = c.ShouldBindJSON(&req)

	adminID := c.GetString(middleware.CtxAdminID)
	adminName := strings.TrimSpace(c.GetString(middleware.CtxAdminUsername))
	if adminName == "" {
		adminName = "Operator CS"
	}

	now := time.Now()
	release, err := h.begin(c.Request.Context())
	if err != nil {
		busy(c)
		return
	}
	defer release()
	if sess, ok := h.calls[id]; ok {
		sess.Status = "ENDED"
		if sess.ClosedByName == "" {
			sess.ClosedByName = adminName
		}
		if note := strings.TrimSpace(req.ResolutionNote); note != "" {
			sess.ResolutionNote = note
		}
		if sess.EndedAt == nil {
			sess.EndedAt = &now
		}
		sess.UpdatedAt = now
		h.persistRecord(sess, adminID)
	}
	response.Success(c, "Panggilan diakhiri", gin.H{"ok": true})
}

// AdminSaveNote: POST /api/v1/admin/cs/calls/:id/note
func (h *Hub) AdminSaveNote(c *gin.Context) {
	id := c.Param("id")
	var req struct {
		ResolutionNote string `json:"resolution_note" binding:"required"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "catatan wajib diisi"})
		return
	}
	note := strings.TrimSpace(req.ResolutionNote)
	release, err := h.begin(c.Request.Context())
	if err != nil {
		busy(c)
		return
	}
	if sess, ok := h.calls[id]; ok {
		sess.ResolutionNote = note
		sess.UpdatedAt = time.Now()
	}
	release()

	if h.db != nil {
		_ = h.db.Model(&CsVoiceCallRecord{}).Where("id = ?", id).Updates(map[string]interface{}{
			"resolution_note": note,
			"updated_at":      time.Now(),
		}).Error
	}
	response.Success(c, "Panggilan diakhiri", gin.H{"ok": true})
}

// AdminUploadRecording: POST /api/v1/admin/cs/calls/:id/recording
func (h *Hub) AdminUploadRecording(c *gin.Context) {
	id := filepath.Base(strings.TrimSpace(c.Param("id")))
	if id == "" || id == "." || id == "/" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "id panggilan tidak valid"})
		return
	}
	// SEC-10: only an existing call, only once (a stored recording is evidence and is never
	// overwritten), only a WebM file, and every upload is audited.
	if !h.callExists(c, id) {
		c.JSON(http.StatusNotFound, gin.H{"error": "panggilan tidak ditemukan"})
		return
	}
	c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, maxRecordingBytes+64*1024)
	file, err := c.FormFile("recording")
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "file rekaman tidak ditemukan atau melebihi 20MB"})
		return
	}
	if file.Size <= 0 || file.Size > maxRecordingBytes {
		c.JSON(http.StatusBadRequest, gin.H{"error": "ukuran rekaman melebihi 20MB"})
		return
	}
	src, err := file.Open()
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "file rekaman tidak dapat dibaca"})
		return
	}
	defer src.Close()
	data, err := io.ReadAll(io.LimitReader(src, maxRecordingBytes+1))
	if err != nil || !isWebM(data) {
		c.JSON(http.StatusBadRequest, gin.H{"error": "format rekaman harus WebM (audio)"})
		return
	}

	dir := h.cfg.RecordingsDir
	if err := os.MkdirAll(dir, 0o750); err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "gagal menyiapkan direktori rekaman"})
		return
	}
	dest := filepath.Join(dir, id+".webm")
	out, err := os.OpenFile(dest, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0o640)
	if err != nil {
		if os.IsExist(err) {
			c.JSON(http.StatusConflict, gin.H{"error": "rekaman panggilan ini sudah tersimpan dan tidak dapat ditimpa"})
			return
		}
		c.JSON(http.StatusInternalServerError, gin.H{"error": "gagal menyimpan rekaman"})
		return
	}
	if _, err := out.Write(data); err != nil {
		_ = out.Close()
		_ = os.Remove(dest)
		c.JSON(http.StatusInternalServerError, gin.H{"error": "gagal menyimpan rekaman"})
		return
	}
	if err := out.Close(); err != nil {
		_ = os.Remove(dest)
		c.JSON(http.StatusInternalServerError, gin.H{"error": "gagal menyimpan rekaman"})
		return
	}
	audit.Record(c.Request.Context(), h.db, "ADMIN", "", "", "CS_CALL_RECORDING_UPLOADED", id, "SUCCESS", "WEB-BACKOFFICE",
		fmt.Sprintf("Rekaman panggilan CS disimpan (%d byte)", len(data)))

	if release, err := h.begin(c.Request.Context()); err == nil {
		if sess, ok := h.calls[id]; ok {
			sess.RecordingPath = dest
			sess.HasRecording = true
			sess.UpdatedAt = time.Now()
		}
		release()
	}

	if h.db != nil {
		_ = h.db.Model(&CsVoiceCallRecord{}).Where("id = ?", id).Updates(map[string]interface{}{
			"recording_path": dest,
			"updated_at":     time.Now(),
		}).Error
	}
	response.Success(c, "Panggilan diakhiri", gin.H{"ok": true})
}

// AdminGetRecording: GET /api/v1/admin/cs/calls/:id/recording
func (h *Hub) AdminGetRecording(c *gin.Context) {
	id := filepath.Base(strings.TrimSpace(c.Param("id")))
	path := ""

	if release, err := h.begin(c.Request.Context()); err == nil {
		if sess, ok := h.calls[id]; ok {
			path = sess.RecordingPath
		}
		release()
	}

	if path == "" && h.db != nil {
		var rec CsVoiceCallRecord
		if err := h.db.First(&rec, "id = ?", id).Error; err == nil {
			path = rec.RecordingPath
		}
	}
	if path == "" {
		path = filepath.Join(h.cfg.RecordingsDir, id+".webm")
	}
	if _, err := os.Stat(path); err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "rekaman belum tersedia"})
		return
	}
	audit.Record(c.Request.Context(), h.db, "ADMIN", "", "", "CS_CALL_RECORDING_ACCESSED", id, "WARNING", "WEB-BACKOFFICE",
		"Rekaman panggilan CS diputar/diunduh petugas")
	c.Header("Content-Type", "audio/webm")
	c.Header("Cache-Control", "no-store")
	c.File(path)
}

// AdminCallHistory: GET /api/v1/admin/cs/calls/history
func (h *Hub) AdminCallHistory(c *gin.Context) {
	if h.db != nil {
		var list []CsVoiceCallRecord
		if err := h.db.Order("created_at DESC").Limit(50).Find(&list).Error; err == nil {
			for i := range list {
				list[i].HasRecording = strings.TrimSpace(list[i].RecordingPath) != ""
			}
			c.JSON(http.StatusOK, gin.H{"history": list})
			return
		}
	}

	release, err := h.begin(c.Request.Context())
	if err != nil {
		busy(c)
		return
	}
	defer release()
	list := make([]CsVoiceCallRecord, 0, len(h.calls))
	for _, sess := range h.calls {
		dur := 0
		if sess.AnsweredAt != nil && sess.EndedAt != nil {
			dur = int(sess.EndedAt.Sub(*sess.AnsweredAt).Seconds())
		}
		list = append(list, CsVoiceCallRecord{
			ID:              sess.ID,
			CustomerUserID:  sess.CustomerUserID,
			CustomerName:    sess.CustomerName,
			CustomerCIF:     sess.CustomerCIF,
			Status:          sess.Status,
			AnsweredByID:    sess.AnsweredByID,
			AnsweredByName:  sess.AnsweredByName,
			AnsweredByRole:  sess.AnsweredByRole,
			ClosedByName:    sess.ClosedByName,
			ResolutionNote:  sess.ResolutionNote,
			HasRecording:    sess.HasRecording,
			DurationSeconds: dur,
			StartedAt:       sess.CreatedAt,
			AnsweredAt:      sess.AnsweredAt,
			EndedAt:         sess.EndedAt,
		})
	}
	sort.Slice(list, func(i, j int) bool {
		return list[i].StartedAt.After(list[j].StartedAt)
	})
	c.JSON(http.StatusOK, gin.H{"history": list})
}

// callExists: the id is a live call or a persisted call record.
func (h *Hub) callExists(c *gin.Context, id string) bool {
	release, err := h.begin(c.Request.Context())
	if err != nil {
		return false
	}
	_, ok := h.calls[id]
	release()
	if ok {
		return true
	}
	if h.db == nil {
		return false
	}
	var n int64
	if err := h.db.WithContext(c.Request.Context()).Model(&CsVoiceCallRecord{}).Where("id = ?", id).Count(&n).Error; err != nil {
		return false
	}
	return n > 0
}

// isWebM checks the EBML magic number and the "webm" doc type of a recording.
func isWebM(b []byte) bool {
	if len(b) < 4 || !bytes.Equal(b[:4], []byte{0x1A, 0x45, 0xDF, 0xA3}) {
		return false
	}
	head := b
	if len(head) > 64 {
		head = head[:64]
	}
	return bytes.Contains(head, []byte("webm"))
}
