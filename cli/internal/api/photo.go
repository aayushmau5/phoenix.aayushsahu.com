package api

import (
	"net/http"
	"time"
)

type Photo struct {
	ID      int64     `json:"id"`
	Caption *string   `json:"caption"`
	Place   *string   `json:"place"`
	TakenAt time.Time `json:"taken_at"`
	Width   int       `json:"width"`
	Height  int       `json:"height"`
}

// PhotoDetails holds the fields to set. Nil fields are left as they are.
type PhotoDetails struct {
	Caption *string `json:"caption,omitempty"`
	Place   *string `json:"place,omitempty"`
}

func (c *Client) ListPhotos() ([]Photo, error) {
	var out []Photo
	err := c.getJSON("/photos", &out)
	return out, err
}

func (c *Client) UploadPhoto(path string, details PhotoDetails, progress *Progress) (Photo, error) {
	fields := map[string]string{}
	if details.Caption != nil {
		fields["caption"] = *details.Caption
	}
	if details.Place != nil {
		fields["place"] = *details.Place
	}

	var out Photo
	err := c.postMultipart("/photos", fields, []formFile{{field: "file", path: path}}, progress, &out)
	return out, err
}

func (c *Client) UpdatePhoto(id string, details PhotoDetails) (Photo, error) {
	var out Photo
	err := c.sendJSON(http.MethodPatch, idPath("/photos", id), details, &out)
	return out, err
}

func (c *Client) DeletePhoto(id string) error {
	return c.delete(idPath("/photos", id))
}
