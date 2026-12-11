package config

import (
	"os"
	"path/filepath"
	"testing"
)

func envFrom(values map[string]string) func(string) string {
	return func(key string) string { return values[key] }
}

func TestPathUsesXDGConfigHome(t *testing.T) {
	path, err := Path(envFrom(map[string]string{"XDG_CONFIG_HOME": "/xdg"}))
	if err != nil {
		t.Fatal(err)
	}
	if want := filepath.Join("/xdg", "hexa", "config.json"); path != want {
		t.Errorf("path = %q, want %q", path, want)
	}
}

func TestPathFallsBackToHomeConfig(t *testing.T) {
	home := t.TempDir()
	t.Setenv("HOME", home)

	path, err := Path(envFrom(nil))
	if err != nil {
		t.Fatal(err)
	}
	if want := filepath.Join(home, ".config", "hexa", "config.json"); path != want {
		t.Errorf("path = %q, want %q", path, want)
	}
}

func TestLoadMissingFileIsEmpty(t *testing.T) {
	cfg, err := Load(filepath.Join(t.TempDir(), "missing.json"))
	if err != nil {
		t.Fatal(err)
	}
	if cfg != (Config{}) {
		t.Errorf("cfg = %+v, want empty", cfg)
	}
}

func TestLoadRejectsInvalidJSON(t *testing.T) {
	path := filepath.Join(t.TempDir(), "config.json")
	if err := os.WriteFile(path, []byte("{"), 0o600); err != nil {
		t.Fatal(err)
	}
	if _, err := Load(path); err == nil {
		t.Error("expected an error for invalid JSON")
	}
}

func TestSaveAndLoad(t *testing.T) {
	path := filepath.Join(t.TempDir(), "hexa", "config.json")
	want := Config{Server: "http://localhost:4000", Token: "secret"}

	if err := Save(path, want); err != nil {
		t.Fatal(err)
	}
	got, err := Load(path)
	if err != nil {
		t.Fatal(err)
	}
	if got != want {
		t.Errorf("got %+v, want %+v", got, want)
	}
}

func TestSaveUsesPrivateModes(t *testing.T) {
	path := filepath.Join(t.TempDir(), "hexa", "config.json")
	if err := Save(path, Config{Token: "secret"}); err != nil {
		t.Fatal(err)
	}

	info, err := os.Stat(path)
	if err != nil {
		t.Fatal(err)
	}
	if mode := info.Mode().Perm(); mode != 0o600 {
		t.Errorf("file mode = %o, want 600", mode)
	}

	dirInfo, err := os.Stat(filepath.Dir(path))
	if err != nil {
		t.Fatal(err)
	}
	if mode := dirInfo.Mode().Perm(); mode != 0o700 {
		t.Errorf("dir mode = %o, want 700", mode)
	}
}

func TestSaveReplacesExistingFile(t *testing.T) {
	path := filepath.Join(t.TempDir(), "config.json")
	if err := Save(path, Config{Token: "old"}); err != nil {
		t.Fatal(err)
	}
	if err := Save(path, Config{Server: "s"}); err != nil {
		t.Fatal(err)
	}

	got, err := Load(path)
	if err != nil {
		t.Fatal(err)
	}
	if got != (Config{Server: "s"}) {
		t.Errorf("got %+v", got)
	}

	entries, _ := os.ReadDir(filepath.Dir(path))
	if len(entries) != 1 {
		t.Errorf("expected only config.json, found %d entries", len(entries))
	}
}

func TestResolvePrecedence(t *testing.T) {
	file := Config{Server: "https://file.example", Token: "file-token"}
	env := envFrom(map[string]string{"HEXA_SERVER": "https://env.example", "HEXA_TOKEN": "env-token"})

	tests := []struct {
		name   string
		file   Config
		flag   string
		env    func(string) string
		server string
		token  string
	}{
		{"defaults", Config{}, "", envFrom(nil), DefaultServer, ""},
		{"file", file, "", envFrom(nil), "https://file.example", "file-token"},
		{"env over file", file, "", env, "https://env.example", "env-token"},
		{"flag over env", file, "https://flag.example/", env, "https://flag.example", "env-token"},
	}

	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			got := Resolve(tt.file, tt.flag, tt.env)
			if got.Server != tt.server || got.Token != tt.token {
				t.Errorf("got %+v, want server %q token %q", got, tt.server, tt.token)
			}
		})
	}
}
