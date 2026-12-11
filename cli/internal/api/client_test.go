package api

import (
	"encoding/json"
	"errors"
	"io"
	"mime"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

type recorded struct {
	method string
	path   string
	auth   string
	body   []byte
	header http.Header
}

// newServer returns a client pointed at a test server that records the
// request and replies with the given status and body.
func newServer(t *testing.T, status int, body string) (*Client, *recorded) {
	t.Helper()
	rec := &recorded{}

	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		rec.method = r.Method
		rec.path = r.URL.Path
		rec.auth = r.Header.Get("Authorization")
		rec.header = r.Header.Clone()
		rec.body, _ = io.ReadAll(r.Body)

		w.Header().Set("Content-Type", "application/json")
		w.WriteHeader(status)
		io.WriteString(w, body)
	}))
	t.Cleanup(srv.Close)

	return New(srv.URL, "tok"), rec
}

func assertRequest(t *testing.T, rec *recorded, method, path string) {
	t.Helper()
	if rec.method != method || rec.path != path {
		t.Errorf("request = %s %s, want %s %s", rec.method, rec.path, method, path)
	}
	if rec.auth != "Bearer tok" {
		t.Errorf("authorization = %q, want %q", rec.auth, "Bearer tok")
	}
}

func decodeBody(t *testing.T, rec *recorded) map[string]any {
	t.Helper()
	var body map[string]any
	if err := json.Unmarshal(rec.body, &body); err != nil {
		t.Fatalf("body is not JSON: %s", rec.body)
	}
	return body
}

func multipartForm(t *testing.T, rec *recorded) *multipart.Form {
	t.Helper()
	mediaType, params, err := mime.ParseMediaType(rec.header.Get("Content-Type"))
	if err != nil || mediaType != "multipart/form-data" {
		t.Fatalf("content type = %q", rec.header.Get("Content-Type"))
	}
	reader := multipart.NewReader(strings.NewReader(string(rec.body)), params["boundary"])
	form, err := reader.ReadForm(1 << 20)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { form.RemoveAll() })
	return form
}

func writeTemp(t *testing.T, name, contents string) string {
	t.Helper()
	path := filepath.Join(t.TempDir(), name)
	if err := os.WriteFile(path, []byte(contents), 0o600); err != nil {
		t.Fatal(err)
	}
	return path
}

func TestLogin(t *testing.T) {
	client, rec := newServer(t, 200, `{"token":"new","email":"me@example.com"}`)
	client.Token = ""

	resp, err := client.Login("me@example.com", "pw", "laptop")
	if err != nil {
		t.Fatal(err)
	}
	if resp.Token != "new" || resp.Email != "me@example.com" {
		t.Errorf("resp = %+v", resp)
	}
	if rec.method != "POST" || rec.path != "/api/cli/login" || rec.auth != "" {
		t.Errorf("request = %s %s auth %q", rec.method, rec.path, rec.auth)
	}
	body := decodeBody(t, rec)
	if body["email"] != "me@example.com" || body["password"] != "pw" || body["device"] != "laptop" {
		t.Errorf("body = %v", body)
	}
}

func TestLogout(t *testing.T) {
	client, rec := newServer(t, 204, "")
	if err := client.Logout(); err != nil {
		t.Fatal(err)
	}
	assertRequest(t, rec, "DELETE", "/api/cli/logout")
}

func TestMe(t *testing.T) {
	client, rec := newServer(t, 200, `{"email":"me@example.com"}`)
	me, err := client.Me()
	if err != nil {
		t.Fatal(err)
	}
	assertRequest(t, rec, "GET", "/api/cli/me")
	if me.Email != "me@example.com" {
		t.Errorf("email = %q", me.Email)
	}
}

func TestListBins(t *testing.T) {
	client, rec := newServer(t, 200, `[{"id":3,"title":"T","expire_at":"2026-12-12T10:00:00Z","file_count":2}]`)
	bins, err := client.ListBins()
	if err != nil {
		t.Fatal(err)
	}
	assertRequest(t, rec, "GET", "/api/cli/bin")
	if len(bins) != 1 || bins[0].ID != 3 || bins[0].FileCount != 2 || bins[0].ExpireAt.IsZero() {
		t.Errorf("bins = %+v", bins)
	}
}

func TestGetBin(t *testing.T) {
	client, rec := newServer(t, 200, `{"id":3,"title":"T","content":"C","files":[{"name":"a.txt","type":"text/plain","url":"http://x/uploads/a.txt"}]}`)
	bin, err := client.GetBin("3")
	if err != nil {
		t.Fatal(err)
	}
	assertRequest(t, rec, "GET", "/api/cli/bin/3")
	if bin.Content != "C" || len(bin.Files) != 1 || bin.Files[0].URL != "http://x/uploads/a.txt" {
		t.Errorf("bin = %+v", bin)
	}
}

func TestCreateBinSendsMultipart(t *testing.T) {
	client, rec := newServer(t, 201, `{"id":9,"title":"T"}`)
	path := writeTemp(t, "notes.txt", "hello")

	var started, done []string
	progress := &Progress{
		Start: func(name string, size int64) { started = append(started, name) },
		Done:  func(name string) { done = append(done, name) },
	}

	bin, err := client.CreateBin(CreateBin{Title: "T", Content: "C", Expire: "2h", Files: []string{path}}, progress)
	if err != nil {
		t.Fatal(err)
	}
	assertRequest(t, rec, "POST", "/api/cli/bin")
	if bin.ID != 9 {
		t.Errorf("id = %d", bin.ID)
	}

	form := multipartForm(t, rec)
	if form.Value["title"][0] != "T" || form.Value["content"][0] != "C" || form.Value["expire"][0] != "2h" {
		t.Errorf("values = %v", form.Value)
	}
	files := form.File["files[]"]
	if len(files) != 1 || files[0].Filename != "notes.txt" || files[0].Size != 5 {
		t.Fatalf("files = %+v", files)
	}
	if len(started) != 1 || len(done) != 1 {
		t.Errorf("progress started %v done %v", started, done)
	}
}

func TestCreateBinReportsUnreadableFile(t *testing.T) {
	client, _ := newServer(t, 201, `{}`)

	_, err := client.CreateBin(CreateBin{Title: "T", Content: "C", Files: []string{"/does/not/exist"}}, nil)
	if err == nil {
		t.Fatal("expected an error")
	}
	var netErr *NetworkError
	if errors.As(err, &netErr) {
		t.Errorf("got network error %v, want the file error", err)
	}
}

func TestUpdateBinSendsOnlyGivenFields(t *testing.T) {
	client, rec := newServer(t, 200, `{"id":3}`)
	title := "New"

	if _, err := client.UpdateBin("3", UpdateBin{Title: &title}); err != nil {
		t.Fatal(err)
	}
	assertRequest(t, rec, "PATCH", "/api/cli/bin/3")
	if body := string(rec.body); body != `{"title":"New"}` {
		t.Errorf("body = %s", body)
	}
}

func TestDeleteBin(t *testing.T) {
	client, rec := newServer(t, 204, "")
	if err := client.DeleteBin("3"); err != nil {
		t.Fatal(err)
	}
	assertRequest(t, rec, "DELETE", "/api/cli/bin/3")
}

func TestDownloadDoesNotSendToken(t *testing.T) {
	client, rec := newServer(t, 200, "file contents")

	var sb strings.Builder
	if err := client.Download(client.Server+"/uploads/x/a.txt", &sb); err != nil {
		t.Fatal(err)
	}
	if sb.String() != "file contents" {
		t.Errorf("contents = %q", sb.String())
	}
	if rec.auth != "" {
		t.Errorf("authorization sent to file URL: %q", rec.auth)
	}
}

func TestListPhotos(t *testing.T) {
	client, rec := newServer(t, 200, `[{"id":1,"caption":null,"place":"Home","taken_at":"2026-01-01T00:00:00Z","width":10,"height":5}]`)
	photos, err := client.ListPhotos()
	if err != nil {
		t.Fatal(err)
	}
	assertRequest(t, rec, "GET", "/api/cli/photos")
	if len(photos) != 1 || photos[0].Caption != nil || *photos[0].Place != "Home" {
		t.Errorf("photos = %+v", photos)
	}
}

func TestUploadPhoto(t *testing.T) {
	client, rec := newServer(t, 201, `{"id":4}`)
	path := writeTemp(t, "pic.jpg", "jpegdata")
	caption := "Hi"

	photo, err := client.UploadPhoto(path, PhotoDetails{Caption: &caption}, nil)
	if err != nil {
		t.Fatal(err)
	}
	assertRequest(t, rec, "POST", "/api/cli/photos")
	if photo.ID != 4 {
		t.Errorf("id = %d", photo.ID)
	}

	form := multipartForm(t, rec)
	if form.Value["caption"][0] != "Hi" {
		t.Errorf("values = %v", form.Value)
	}
	if _, ok := form.Value["place"]; ok {
		t.Error("place sent although not given")
	}
	if files := form.File["file"]; len(files) != 1 || files[0].Filename != "pic.jpg" {
		t.Errorf("files = %+v", files)
	}
}

func TestUpdatePhoto(t *testing.T) {
	client, rec := newServer(t, 200, `{"id":4}`)
	place := "Hill"

	if _, err := client.UpdatePhoto("4", PhotoDetails{Place: &place}); err != nil {
		t.Fatal(err)
	}
	assertRequest(t, rec, "PATCH", "/api/cli/photos/4")
	if body := string(rec.body); body != `{"place":"Hill"}` {
		t.Errorf("body = %s", body)
	}
}

func TestDeletePhoto(t *testing.T) {
	client, rec := newServer(t, 204, "")
	if err := client.DeletePhoto("4"); err != nil {
		t.Fatal(err)
	}
	assertRequest(t, rec, "DELETE", "/api/cli/photos/4")
}

func TestErrorDecoding(t *testing.T) {
	tests := []struct {
		name    string
		status  int
		body    string
		message string
	}{
		{"unauthorized", 401, `{"error":"invalid or missing token"}`, "invalid or missing token"},
		{"not found", 404, `{"error":"not found"}`, "not found"},
		{"validation", 422, `{"error":"validation failed","details":{"title":["can't be blank"],"content":["can't be blank"]}}`, "content can't be blank, title can't be blank"},
		{"phoenix error body", 413, `{"errors":{"detail":"Request Entity Too Large"}}`, "Request Entity Too Large"},
		{"non JSON body", 502, `<html>bad gateway</html>`, "bad gateway"},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			client, _ := newServer(t, tt.status, tt.body)
			_, err := client.ListBins()

			var apiErr *Error
			if !errors.As(err, &apiErr) {
				t.Fatalf("err = %v, want *Error", err)
			}
			if apiErr.Status != tt.status || err.Error() != tt.message {
				t.Errorf("got %d %q, want %d %q", apiErr.Status, err.Error(), tt.status, tt.message)
			}
			if !IsStatus(err, tt.status) {
				t.Error("IsStatus = false")
			}
		})
	}
}

func TestNetworkFailureNamesServer(t *testing.T) {
	srv := httptest.NewServer(http.NotFoundHandler())
	server := srv.URL
	srv.Close()

	_, err := New(server, "tok").ListBins()

	var netErr *NetworkError
	if !errors.As(err, &netErr) {
		t.Fatalf("err = %v, want *NetworkError", err)
	}
	if err.Error() != "can't reach "+server {
		t.Errorf("message = %q", err.Error())
	}
}
