package api

import (
	"encoding/json"
	"fmt"
	"strconv"
	"strings"
	"time"
)

// Time accepts years past 9999, which the server sends for bins with very
// long expiries and which time.Time refuses to decode or encode.
type Time struct {
	time.Time
}

func (t *Time) UnmarshalJSON(data []byte) error {
	if string(data) == "null" {
		t.Time = time.Time{}
		return nil
	}

	var s string
	if err := json.Unmarshal(data, &s); err != nil {
		return err
	}

	parsed, err := parseTime(s)
	if err != nil {
		return err
	}
	t.Time = parsed
	return nil
}

func (t Time) MarshalJSON() ([]byte, error) {
	if t.IsZero() {
		return []byte("null"), nil
	}
	if t.Year() >= 0 && t.Year() <= 9999 {
		return t.Time.MarshalJSON()
	}
	s := strconv.Itoa(t.Year()) + t.Format("-01-02T15:04:05.999999999Z07:00")
	return json.Marshal(s)
}

func parseTime(s string) (time.Time, error) {
	if t, err := time.Parse(time.RFC3339Nano, s); err == nil {
		return t, nil
	}

	yearEnd := strings.IndexByte(s, '-')
	if yearEnd <= 4 {
		return time.Time{}, fmt.Errorf("invalid time %q", s)
	}
	year, err := strconv.Atoi(s[:yearEnd])
	if err != nil {
		return time.Time{}, fmt.Errorf("invalid time %q", s)
	}
	rest, err := time.Parse(time.RFC3339Nano, "2000"+s[yearEnd:])
	if err != nil {
		return time.Time{}, fmt.Errorf("invalid time %q", s)
	}
	return time.Date(year, rest.Month(), rest.Day(), rest.Hour(), rest.Minute(),
		rest.Second(), rest.Nanosecond(), rest.Location()), nil
}
