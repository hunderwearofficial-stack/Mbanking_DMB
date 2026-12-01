package tilaka

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"os"
	"strings"
	"time"
)

// Config holds Tilaka Dukcapil e-KYC API configuration loaded from environment variables.
type Config struct {
	Enabled      bool
	BaseURL      string
	ClientID     string
	ClientSecret string
	ChannelID    string
}

// LoadConfigFromEnv loads Tilaka configuration from environment variables.
func LoadConfigFromEnv() Config {
	enabled := strings.EqualFold(strings.TrimSpace(os.Getenv("TILAKA_ENABLED")), "true")
	baseURL := strings.TrimRight(strings.TrimSpace(os.Getenv("TILAKA_BASE_URL")), "/")
	if baseURL == "" {
		baseURL = "https://sb-api.tilaka.id"
	}
	return Config{
		Enabled:      enabled,
		BaseURL:      baseURL,
		ClientID:     strings.TrimSpace(os.Getenv("TILAKA_CLIENT_ID")),
		ClientSecret: strings.TrimSpace(os.Getenv("TILAKA_CLIENT_SECRET")),
		ChannelID:    strings.TrimSpace(os.Getenv("TILAKA_CHANNEL_ID")),
	}
}

type VerifyRequest struct {
	NIK               string
	FullName          string
	KTPImageBase64    string
	SelfieImageBase64 string
}

type VerifyResult struct {
	Provider        string
	ReferenceID     string
	DukcapilMatched bool
	LivenessScore   float64
	FaceMatchScore  float64
	Message         string
}

// Client is a config-driven adapter for Tilaka e-KYC + Dukcapil verification.
type Client struct {
	cfg  Config
	http *http.Client
}

func NewClientFromEnv() *Client {
	return NewClient(LoadConfigFromEnv())
}

// NewClient builds the client from the validated application configuration (SEC-06).
func NewClient(cfg Config) *Client {
	if strings.TrimSpace(cfg.BaseURL) == "" {
		cfg.BaseURL = "https://sb-api.tilaka.id"
	}
	return &Client{cfg: cfg, http: &http.Client{Timeout: 12 * time.Second}}
}

func (c *Client) IsLive() bool {
	return c != nil && c.cfg.Enabled && c.cfg.ClientID != "" && c.cfg.ClientSecret != ""
}

// VerifyKTPAndSelfie performs KTP + Selfie Dukcapil verification via Tilaka when
// TILAKA_ENABLED=true and credentials are configured. Otherwise it states that NO
// verification took place: it never reports a Dukcapil match or scores it did not obtain
// (SEC-06), so the officer reviewing the submission knows it must be checked manually.
func (c *Client) VerifyKTPAndSelfie(ctx context.Context, req VerifyRequest) (*VerifyResult, error) {
	if !c.IsLive() {
		return &VerifyResult{
			Provider:        "TILAKA_NOT_CONFIGURED",
			ReferenceID:     fmt.Sprintf("NOVERIFY-%d", time.Now().UnixMilli()),
			DukcapilMatched: false,
			Message:         "Verifikasi Dukcapil tidak dilakukan (Tilaka belum dikonfigurasi); wajib ditinjau manual oleh petugas",
		}, nil
	}

	token, err := c.fetchAccessToken(ctx)
	if err != nil {
		return nil, err
	}

	payload := map[string]interface{}{
		"channel_id":   c.cfg.ChannelID,
		"nik":          strings.TrimSpace(req.NIK),
		"name":         strings.TrimSpace(req.FullName),
		"ktp_image":    req.KTPImageBase64,
		"selfie_image": req.SelfieImageBase64,
	}
	bodyBytes, err := json.Marshal(payload)
	if err != nil {
		return nil, err
	}

	httpReq, err := http.NewRequestWithContext(ctx, http.MethodPost, c.cfg.BaseURL+"/api/v1/ekyc/dukcapil-verify", bytes.NewReader(bodyBytes))
	if err != nil {
		return nil, err
	}
	httpReq.Header.Set("Content-Type", "application/json")
	httpReq.Header.Set("Authorization", "Bearer "+token)

	resp, err := c.http.Do(httpReq)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()

	var parsed struct {
		Success        bool    `json:"success"`
		ReferenceID    string  `json:"reference_id"`
		DukcapilMatch  bool    `json:"dukcapil_match"`
		FaceMatchScore float64 `json:"face_match_score"`
		LivenessScore  float64 `json:"liveness_score"`
		Message        string  `json:"message"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&parsed); err != nil {
		return nil, fmt.Errorf("gagal membaca respons Tilaka: %w", err)
	}
	if resp.StatusCode >= 400 || !parsed.Success {
		msg := strings.TrimSpace(parsed.Message)
		if msg == "" {
			msg = "verifikasi Tilaka/Dukcapil gagal"
		}
		return nil, errors.New(msg)
	}

	return &VerifyResult{
		Provider:        "TILAKA_LIVE",
		ReferenceID:     parsed.ReferenceID,
		DukcapilMatched: parsed.DukcapilMatch,
		LivenessScore:   parsed.LivenessScore,
		FaceMatchScore:  parsed.FaceMatchScore,
		Message:         parsed.Message,
	}, nil
}

func (c *Client) fetchAccessToken(ctx context.Context) (string, error) {
	body, _ := json.Marshal(map[string]string{
		"client_id":     c.cfg.ClientID,
		"client_secret": c.cfg.ClientSecret,
		"grant_type":    "client_credentials",
	})
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, c.cfg.BaseURL+"/oauth/token", bytes.NewReader(body))
	if err != nil {
		return "", err
	}
	req.Header.Set("Content-Type", "application/json")
	resp, err := c.http.Do(req)
	if err != nil {
		return "", err
	}
	defer resp.Body.Close()

	var tok struct {
		AccessToken string `json:"access_token"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&tok); err != nil || strings.TrimSpace(tok.AccessToken) == "" {
		return "", errors.New("gagal autentikasi token Tilaka")
	}
	return tok.AccessToken, nil
}
