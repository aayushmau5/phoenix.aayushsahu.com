package cmd

import (
	"errors"
	"fmt"
	"os"
	"strings"

	"github.com/spf13/cobra"
	"golang.org/x/term"

	"hexa/internal/api"
	"hexa/internal/config"
)

func newLoginCmd(a *app) *cobra.Command {
	var device string

	cmd := &cobra.Command{
		Use:   "login",
		Short: "Log in and store a token for this machine",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, args []string) error {
			return a.login(device)
		},
	}
	cmd.Flags().StringVar(&device, "device", "", "name for this machine in the session list (default: hostname)")
	return cmd
}

func (a *app) login(device string) error {
	path, file, err := a.loadConfig()
	if err != nil {
		return err
	}
	server := config.Resolve(file, a.serverFlag, a.getenv).Server

	email, err := a.prompt("Email: ")
	if err != nil {
		return err
	}
	password, err := a.readPassword()
	if err != nil {
		return err
	}
	if email == "" || password == "" {
		return errors.New("email and password are required")
	}

	if device == "" {
		device, _ = os.Hostname()
	}

	resp, err := api.New(server, "").Login(email, password, device)
	if api.IsStatus(err, 401) {
		return errors.New("invalid email or password")
	}
	if err != nil {
		return err
	}

	if err := config.Save(path, config.Config{Server: server, Token: resp.Token}); err != nil {
		return err
	}
	fmt.Fprintf(a.stdout, "logged in as %s on %s\n", resp.Email, server)
	return nil
}

// readPassword reads without echo from a terminal, or a plain line when
// stdin is piped.
func (a *app) readPassword() (string, error) {
	if !a.stdinIsTerminal() {
		return a.prompt("Password: ")
	}

	fmt.Fprint(a.stderr, "Password: ")
	password, err := term.ReadPassword(int(a.stdin.(*os.File).Fd()))
	fmt.Fprintln(a.stderr)
	if err != nil {
		return "", errors.New("can't read password")
	}
	return strings.TrimSpace(string(password)), nil
}

func newLogoutCmd(a *app) *cobra.Command {
	return &cobra.Command{
		Use:   "logout",
		Short: "Revoke this machine's token and forget it",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, args []string) error {
			return a.logout()
		},
	}
}

func (a *app) logout() error {
	path, file, err := a.loadConfig()
	if err != nil {
		return err
	}
	cfg := config.Resolve(file, a.serverFlag, a.getenv)
	if cfg.Token == "" {
		return errors.New("not logged in")
	}

	err = api.New(cfg.Server, cfg.Token).Logout()
	if err != nil && !api.IsStatus(err, 401) {
		return err
	}

	file.Token = ""
	if err := config.Save(path, file); err != nil {
		return err
	}
	fmt.Fprintln(a.stdout, "logged out")
	return nil
}

func newWhoamiCmd(a *app) *cobra.Command {
	return &cobra.Command{
		Use:   "whoami",
		Short: "Print the logged-in email and server",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, args []string) error {
			client, err := a.client()
			if err != nil {
				return err
			}
			me, err := client.Me()
			if err != nil {
				return err
			}
			fmt.Fprintf(a.stdout, "%s on %s\n", me.Email, client.Server)
			return nil
		},
	}
}
