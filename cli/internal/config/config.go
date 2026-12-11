package config

import (
	"encoding/json"
	"errors"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"strings"
)

const DefaultServer = "https://phoenix.aayushsahu.com"

type Config struct {
	Server string `json:"server,omitempty"`
	Token  string `json:"token,omitempty"`
}

// Path returns the config file location: $XDG_CONFIG_HOME/hexa/config.json,
// or ~/.config/hexa/config.json when XDG_CONFIG_HOME is unset.
func Path(getenv func(string) string) (string, error) {
	dir := getenv("XDG_CONFIG_HOME")
	if dir == "" {
		home, err := os.UserHomeDir()
		if err != nil {
			return "", fmt.Errorf("can't find home directory: %w", err)
		}
		dir = filepath.Join(home, ".config")
	}
	return filepath.Join(dir, "hexa", "config.json"), nil
}

// Load reads the config file. A missing file is an empty config.
func Load(path string) (Config, error) {
	var cfg Config

	data, err := os.ReadFile(path)
	if errors.Is(err, fs.ErrNotExist) {
		return cfg, nil
	}
	if err != nil {
		return cfg, fmt.Errorf("can't read config: %w", err)
	}

	if err := json.Unmarshal(data, &cfg); err != nil {
		return cfg, fmt.Errorf("can't parse config %s: %w", path, err)
	}
	return cfg, nil
}

// Save writes the config file with mode 0600 in a directory with mode 0700.
// The file is replaced atomically so a failed write keeps the old config.
func Save(path string, cfg Config) error {
	dir := filepath.Dir(path)
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return fmt.Errorf("can't create config directory: %w", err)
	}

	data, err := json.MarshalIndent(cfg, "", "  ")
	if err != nil {
		return err
	}

	tmp, err := os.CreateTemp(dir, ".config-*.json")
	if err != nil {
		return fmt.Errorf("can't write config: %w", err)
	}
	defer os.Remove(tmp.Name())

	if err := tmp.Chmod(0o600); err != nil {
		tmp.Close()
		return fmt.Errorf("can't write config: %w", err)
	}
	if _, err := tmp.Write(append(data, '\n')); err != nil {
		tmp.Close()
		return fmt.Errorf("can't write config: %w", err)
	}
	if err := tmp.Close(); err != nil {
		return fmt.Errorf("can't write config: %w", err)
	}
	if err := os.Rename(tmp.Name(), path); err != nil {
		return fmt.Errorf("can't write config: %w", err)
	}
	return nil
}

// Resolve picks the server and token to use. Precedence, highest first:
// the --server flag, the HEXA_SERVER and HEXA_TOKEN env vars, the config
// file, then the default server.
func Resolve(file Config, serverFlag string, getenv func(string) string) Config {
	cfg := Config{
		Server: firstNonEmpty(serverFlag, getenv("HEXA_SERVER"), file.Server, DefaultServer),
		Token:  firstNonEmpty(getenv("HEXA_TOKEN"), file.Token),
	}
	cfg.Server = strings.TrimRight(cfg.Server, "/")
	return cfg
}

func firstNonEmpty(values ...string) string {
	for _, v := range values {
		if v != "" {
			return v
		}
	}
	return ""
}
