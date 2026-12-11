package api

import (
	"errors"
	"fmt"
	"io"
	"mime/multipart"
	"net/http"
	"os"
	"path/filepath"
)

// Progress receives a call before and after each file is sent. Either
// field may be nil.
type Progress struct {
	Start func(name string, size int64)
	Done  func(name string)
}

func (p *Progress) start(name string, size int64) {
	if p != nil && p.Start != nil {
		p.Start(name, size)
	}
}

func (p *Progress) done(name string) {
	if p != nil && p.Done != nil {
		p.Done(name)
	}
}

type formFile struct {
	field string
	path  string
}

// postMultipart streams fields and files as a multipart body, so large
// files are never held in memory.
func (c *Client) postMultipart(path string, fields map[string]string, files []formFile, progress *Progress, out any) error {
	pr, pw := io.Pipe()
	mw := multipart.NewWriter(pw)
	writeErr := make(chan error, 1)

	go func() {
		err := writeMultipart(mw, fields, files, progress)
		pw.CloseWithError(err)
		writeErr <- err
	}()

	req, err := c.newRequest(http.MethodPost, path, pr)
	if err != nil {
		pr.Close()
		return err
	}
	req.Header.Set("Content-Type", mw.FormDataContentType())

	err = c.do(req, out)
	pr.CloseWithError(io.ErrClosedPipe)

	// A local failure, such as a file that can't be read, also breaks the
	// request. Report it rather than the request error it caused.
	if werr := <-writeErr; err != nil && werr != nil && !errors.Is(werr, io.ErrClosedPipe) {
		return werr
	}
	return err
}

func writeMultipart(mw *multipart.Writer, fields map[string]string, files []formFile, progress *Progress) error {
	for name, value := range fields {
		if err := mw.WriteField(name, value); err != nil {
			return err
		}
	}

	for _, f := range files {
		if err := writeFile(mw, f, progress); err != nil {
			return err
		}
	}

	return mw.Close()
}

func writeFile(mw *multipart.Writer, f formFile, progress *Progress) error {
	file, err := os.Open(f.path)
	if err != nil {
		return err
	}
	defer file.Close()

	info, err := file.Stat()
	if err != nil {
		return err
	}

	name := filepath.Base(f.path)
	progress.start(name, info.Size())

	part, err := mw.CreateFormFile(f.field, name)
	if err != nil {
		return err
	}
	if _, err := io.Copy(part, file); err != nil {
		return fmt.Errorf("can't send %s: %w", name, err)
	}

	progress.done(name)
	return nil
}
