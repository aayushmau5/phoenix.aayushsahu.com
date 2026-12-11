package api

import (
	"errors"
	"fmt"
	"io"
	"net/http"
	"time"
)

type BinSummary struct {
	ID        int64     `json:"id"`
	Title     string    `json:"title"`
	ExpireAt  time.Time `json:"expire_at"`
	FileCount int       `json:"file_count"`
}

type BinFile struct {
	Name string `json:"name"`
	Type string `json:"type"`
	URL  string `json:"url"`
}

type Bin struct {
	ID       int64     `json:"id"`
	Title    string    `json:"title"`
	Content  string    `json:"content"`
	ExpireAt time.Time `json:"expire_at"`
	Files    []BinFile `json:"files"`
}

type CreateBin struct {
	Title   string
	Content string
	Expire  string
	Files   []string
}

// UpdateBin holds the fields to change. Nil fields are left as they are.
type UpdateBin struct {
	Title   *string `json:"title,omitempty"`
	Content *string `json:"content,omitempty"`
	Expire  *string `json:"expire,omitempty"`
}

func (c *Client) ListBins() ([]BinSummary, error) {
	var out []BinSummary
	err := c.getJSON("/bin", &out)
	return out, err
}

func (c *Client) GetBin(id string) (Bin, error) {
	var out Bin
	err := c.getJSON(idPath("/bin", id), &out)
	return out, err
}

func (c *Client) CreateBin(in CreateBin, progress *Progress) (Bin, error) {
	fields := map[string]string{"title": in.Title, "content": in.Content}
	if in.Expire != "" {
		fields["expire"] = in.Expire
	}

	files := make([]formFile, len(in.Files))
	for i, path := range in.Files {
		files[i] = formFile{field: "files[]", path: path}
	}

	var out Bin
	err := c.postMultipart("/bin", fields, files, progress, &out)
	return out, err
}

func (c *Client) UpdateBin(id string, in UpdateBin) (Bin, error) {
	var out Bin
	err := c.sendJSON(http.MethodPatch, idPath("/bin", id), in, &out)
	return out, err
}

func (c *Client) DeleteBin(id string) error {
	return c.delete(idPath("/bin", id))
}

// Download writes the file at url to w. File URLs are public, so the
// token is not sent.
func (c *Client) Download(url string, w io.Writer) error {
	req, err := http.NewRequest(http.MethodGet, url, nil)
	if err != nil {
		return err
	}

	resp, err := c.HTTP.Do(req)
	if err != nil {
		return &NetworkError{Server: req.URL.Host, Err: err}
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		return decodeError(resp)
	}

	if _, err := io.Copy(w, resp.Body); err != nil {
		var netErr interface{ Timeout() bool }
		if errors.As(err, &netErr) {
			return &NetworkError{Server: req.URL.Host, Err: err}
		}
		return fmt.Errorf("download failed: %w", err)
	}
	return nil
}
