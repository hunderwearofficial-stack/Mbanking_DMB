package voicecall

import (
	"fmt"
	"net/http"
	"os"
	"path/filepath"
	"sort"
	"strconv"
	"strings"
	"sync"
	"time"

	"mbanking-bpr/pkg/middleware"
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

// Hub manages multi-operator WebRTC signaling, FIFO queue, call logs, and recordings.
type Hub struct {
	mu    sync.RWMutex
	calls map[string]*CallSession
	db    *gorm.DB
}

func NewHub() *Hub {
	return &Hub{calls: make(map[string]*CallSession)}
}

func NewHubWithDB(db *gorm.DB) *Hub {
	if db != nil {
		_ = db.AutoMigrate(&CsVoiceCallRecord{})
	}
	return &Hub{
		calls: make(map[string]*CallSession),
		db:    db,
	}
}

func iceServersFromEnv() []ICEServer {
	servers := []ICEServer{
		{URLs: []string{"stun:stun.l.google.com:19302", "stun:stun1.l.google.com:19302"}},
	}
	if turnURL := strings.TrimSpace(os.Getenv("TURN_URL")); turnURL != "" {
		servers = append(servers, ICEServer{
			URLs:       []string{turnURL},
			Username:   strings.TrimSpace(os.Getenv("TURN_USER")),
			Credential: strings.TrimSpace(os.Getenv("TURN_PASS")),
		})
	}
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
		"ice_servers": iceServersFromEnv(),
	})
}

// CustomerStartCall: POST /api/v1/cs/call/start
func (h *Hub) CustomerStartCall(c *gin.Context) {
	var req struct {
		Offer        SDPPayload `json:"offer" binding:"required"`
		CustomerName string     `json:"customer_name"`
		CustomerCIF  string     `json:"customer_cif"`
	}
	if err := c.ShouldBindJSON(&req); err != nil || strings.TrimSpace(req.Offer.SDP) == "" {
		response.BadRequest(c, "offer SDP wajib diisi", nil)
		return
	}
	uid := c.GetString("userID")
	name := strings.TrimSpace(req.CustomerName)
	if name == "" {
		name = "Nasabah Bank DMB"
	}

	now := time.Now()
	sess := &CallSession{
		ID:             uuid.NewString(),
		CustomerUserID: uid,
		CustomerName:   name,
		CustomerCIF:    strings.TrimSpace(req.CustomerCIF),
		Status:         "RINGING",
		Offer:          &req.Offer,
		CreatedAt:      now,
		UpdatedAt:      now,
	}

	h.mu.Lock()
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
	h.mu.Unlock()

	response.Success(c, "Panggilan CS dimulai", gin.H{
		"call_id":        sess.ID,
		"status":         sess.Status,
		"queue_position": qPos,
		"ice_servers":    iceServersFromEnv(),
	})
}

// CustomerAddCandidate: POST /api/v1/cs/call/:id/candidate
func (h *Hub) CustomerAddCandidate(c *gin.Context) {
	id := c.Param("id")
	uid := c.GetString("userID")
	var cand ICECandidate
	if err := c.ShouldBindJSON(&cand); err != nil || strings.TrimSpace(cand.Candidate) == "" {
		response.BadRequest(c, "ICE candidate tidak valid", nil)
		return
	}
	h.mu.Lock()
	defer h.mu.Unlock()
	sess, ok := h.calls[id]
	if !ok || sess.CustomerUserID != uid {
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
	uid := c.GetString("userID")
	since, _ := strconv.Atoi(c.DefaultQuery("since", "0"))
	if since < 0 {
		since = 0
	}

	h.mu.RLock()
	defer h.mu.RUnlock()
	sess, ok := h.calls[id]
	if !ok || sess.CustomerUserID != uid {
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
	uid := c.GetString("userID")
	now := time.Now()
	h.mu.Lock()
	defer h.mu.Unlock()
	sess, ok := h.calls[id]
	if ok && sess.CustomerUserID == uid && sess.Status != "ENDED" {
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
	h.mu.RLock()
	defer h.mu.RUnlock()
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
		"ice_servers": iceServersFromEnv(),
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

	h.mu.Lock()
	defer h.mu.Unlock()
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
	h.mu.Lock()
	defer h.mu.Unlock()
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
	h.mu.RLock()
	defer h.mu.RUnlock()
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
	h.mu.Lock()
	defer h.mu.Unlock()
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
	h.mu.Lock()
	if sess, ok := h.calls[id]; ok {
		sess.ResolutionNote = note
		sess.UpdatedAt = time.Now()
	}
	h.mu.Unlock()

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
	file, err := c.FormFile("recording")
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "file rekaman tidak ditemukan"})
		return
	}
	if file.Size > 20*1024*1024 {
		c.JSON(http.StatusBadRequest, gin.H{"error": "ukuran rekaman melebihi 20MB"})
		return
	}

	dir := filepath.Join("storage", "call_recordings")
	if err := os.MkdirAll(dir, 0o750); err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "gagal menyiapkan direktori rekaman"})
		return
	}
	dest := filepath.Join(dir, id+".webm")
	if err := c.SaveUploadedFile(file, dest); err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "gagal menyimpan rekaman"})
		return
	}

	h.mu.Lock()
	if sess, ok := h.calls[id]; ok {
		sess.RecordingPath = dest
		sess.HasRecording = true
		sess.UpdatedAt = time.Now()
	}
	h.mu.Unlock()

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

	h.mu.RLock()
	if sess, ok := h.calls[id]; ok {
		path = sess.RecordingPath
	}
	h.mu.RUnlock()

	if path == "" && h.db != nil {
		var rec CsVoiceCallRecord
		if err := h.db.First(&rec, "id = ?", id).Error; err == nil {
			path = rec.RecordingPath
		}
	}
	if path == "" {
		path = filepath.Join("storage", "call_recordings", id+".webm")
	}
	if _, err := os.Stat(path); err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "rekaman belum tersedia"})
		return
	}
	c.Header("Content-Type", "audio/webm")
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

	h.mu.RLock()
	defer h.mu.RUnlock()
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
