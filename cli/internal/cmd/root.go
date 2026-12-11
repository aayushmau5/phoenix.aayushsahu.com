package cmd

import (
	"bufio"
	"errors"
	"fmt"
	"io"
	"os"
	"strings"

	"github.com/spf13/cobra"
	"golang.org/x/term"

	"hexa/internal/api"
	"hexa/internal/config"
)

const notLoggedIn = `not logged in or token revoked, run "hexa login"`

// usageError is a mistake in how a command was called. It exits with 2
// and prints the command's usage.
type usageError struct{ msg string }

func (e usageError) Error() string { return e.msg }

func usagef(format string, args ...any) error {
	return usageError{msg: fmt.Sprintf(format, args...)}
}

// exitError ends the program with a code after the command has already
// printed what went wrong.
type exitError struct{ code int }

func (e exitError) Error() string { return fmt.Sprintf("exit %d", e.code) }

type app struct {
	stdin  io.Reader
	stdout io.Writer
	stderr io.Writer
	getenv func(string) string

	serverFlag string
	reader     *bufio.Reader
}

func (a *app) stdinIsTerminal() bool {
	f, ok := a.stdin.(*os.File)
	return ok && term.IsTerminal(int(f.Fd()))
}

func (a *app) configPath() (string, error) {
	return config.Path(a.getenv)
}

func (a *app) loadConfig() (string, config.Config, error) {
	path, err := a.configPath()
	if err != nil {
		return "", config.Config{}, err
	}
	cfg, err := config.Load(path)
	return path, cfg, err
}

func (a *app) settings() (config.Config, error) {
	_, file, err := a.loadConfig()
	if err != nil {
		return config.Config{}, err
	}
	return config.Resolve(file, a.serverFlag, a.getenv), nil
}

// client returns an API client for a logged-in user.
func (a *app) client() (*api.Client, error) {
	cfg, err := a.settings()
	if err != nil {
		return nil, err
	}
	if cfg.Token == "" {
		return nil, errors.New(notLoggedIn)
	}
	return api.New(cfg.Server, cfg.Token), nil
}

func (a *app) line() *bufio.Reader {
	if a.reader == nil {
		a.reader = bufio.NewReader(a.stdin)
	}
	return a.reader
}

func (a *app) prompt(label string) (string, error) {
	fmt.Fprint(a.stderr, label)
	text, err := a.line().ReadString('\n')
	if err != nil && !(errors.Is(err, io.EOF) && text != "") {
		return "", fmt.Errorf("can't read %s", strings.TrimSuffix(strings.ToLower(label), ": "))
	}
	return strings.TrimSpace(text), nil
}

// confirm asks a yes/no question. Only "y" or "yes" counts as yes.
func (a *app) confirm(question string) (bool, error) {
	answer, err := a.prompt(question + " [y/N] ")
	if err != nil {
		return false, nil
	}
	answer = strings.ToLower(answer)
	return answer == "y" || answer == "yes", nil
}

func newRootCmd(a *app) *cobra.Command {
	root := &cobra.Command{
		Use:           "hexa",
		Short:         "Command-line client for bin and photos",
		SilenceErrors: true,
		SilenceUsage:  true,
	}
	root.PersistentFlags().StringVar(&a.serverFlag, "server", "", "server URL (default from config or "+config.DefaultServer+")")
	root.SetFlagErrorFunc(func(_ *cobra.Command, err error) error {
		return usageError{msg: err.Error()}
	})
	root.SetIn(a.stdin)
	root.SetOut(a.stdout)
	root.SetErr(a.stderr)

	root.AddCommand(
		newLoginCmd(a),
		newLogoutCmd(a),
		newWhoamiCmd(a),
		newBinCmd(a),
		newPhotoCmd(a),
	)
	return root
}

// Execute runs hexa with the process's arguments and returns the exit code.
func Execute() int {
	a := &app{stdin: os.Stdin, stdout: os.Stdout, stderr: os.Stderr, getenv: os.Getenv}
	return run(a, os.Args[1:])
}

func run(a *app, args []string) int {
	root := newRootCmd(a)
	root.SetArgs(args)

	cmd, err := root.ExecuteC()
	if err == nil {
		return 0
	}

	var exit exitError
	if errors.As(err, &exit) {
		return exit.code
	}

	if isUsageError(err) {
		fmt.Fprintf(a.stderr, "error: %s\n\n", err)
		fmt.Fprint(a.stderr, cmd.UsageString())
		return 2
	}

	fmt.Fprintf(a.stderr, "error: %s\n", describe(err))
	return 1
}

func isUsageError(err error) bool {
	var usage usageError
	if errors.As(err, &usage) {
		return true
	}
	msg := err.Error()
	return strings.HasPrefix(msg, "unknown command") ||
		strings.HasPrefix(msg, "accepts ") ||
		strings.HasPrefix(msg, "requires at least")
}

func describe(err error) string {
	if api.IsStatus(err, 401) {
		return notLoggedIn
	}
	return err.Error()
}

// notFound turns a 404 into a message naming the item.
func notFound(err error, kind, id string) error {
	if api.IsStatus(err, 404) {
		return fmt.Errorf("%s %s not found", kind, id)
	}
	return err
}

// groupCmd makes a command that only holds subcommands. Run without a
// subcommand, or with an unknown one, it is a usage error.
func groupCmd(use, short string) *cobra.Command {
	return &cobra.Command{
		Use:   use,
		Short: short,
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, args []string) error {
			return usagef("missing subcommand")
		},
	}
}
