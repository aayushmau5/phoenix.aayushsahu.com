package cmd

import (
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"path/filepath"
	"regexp"
	"strconv"

	"github.com/spf13/cobra"

	"hexa/internal/api"
	"hexa/internal/output"
)

var expirePattern = regexp.MustCompile(`^[1-9][0-9]*[mhd]$`)

func validateExpire(expire string) error {
	if !expirePattern.MatchString(expire) {
		return usagef("--expire must look like 30m, 12h or 7d, got %q", expire)
	}
	return nil
}

func newBinCmd(a *app) *cobra.Command {
	cmd := groupCmd("bin", "Manage bin pastes")
	cmd.AddCommand(
		newBinListCmd(a),
		newBinShowCmd(a),
		newBinCreateCmd(a),
		newBinEditCmd(a),
		newBinDeleteCmd(a),
		newBinDownloadCmd(a),
	)
	return cmd
}

func newBinListCmd(a *app) *cobra.Command {
	var asJSON bool

	cmd := &cobra.Command{
		Use:   "list",
		Short: "List pastes",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, args []string) error {
			client, err := a.client()
			if err != nil {
				return err
			}
			bins, err := client.ListBins()
			if err != nil {
				return err
			}
			if asJSON {
				return output.JSON(a.stdout, bins)
			}

			rows := make([][]string, len(bins))
			for i, b := range bins {
				rows[i] = []string{
					strconv.FormatInt(b.ID, 10),
					output.Cell(b.Title, 50),
					output.Time(b.ExpireAt.Time),
					strconv.Itoa(b.FileCount),
				}
			}
			return output.Table(a.stdout, []string{"ID", "TITLE", "EXPIRES", "FILES"}, rows)
		},
	}
	cmd.Flags().BoolVar(&asJSON, "json", false, "print JSON")
	return cmd
}

func newBinShowCmd(a *app) *cobra.Command {
	var asJSON bool

	cmd := &cobra.Command{
		Use:   "show <id>",
		Short: "Show a paste",
		Args:  cobra.ExactArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			client, err := a.client()
			if err != nil {
				return err
			}
			bin, err := client.GetBin(args[0])
			if err != nil {
				return notFound(err, "bin", args[0])
			}
			if asJSON {
				return output.JSON(a.stdout, bin)
			}
			a.printBin(bin)
			return nil
		},
	}
	cmd.Flags().BoolVar(&asJSON, "json", false, "print JSON")
	return cmd
}

func (a *app) printBin(bin api.Bin) {
	fmt.Fprintf(a.stdout, "Title:   %s\n", bin.Title)
	fmt.Fprintf(a.stdout, "Expires: %s\n", output.Time(bin.ExpireAt.Time))

	if len(bin.Files) > 0 {
		fmt.Fprintln(a.stdout, "Files:")
		rows := make([][]string, len(bin.Files))
		for i, f := range bin.Files {
			rows[i] = []string{"  " + f.Name, f.URL}
		}
		output.Table(a.stdout, []string{"  NAME", "URL"}, rows)
	}

	fmt.Fprintln(a.stdout)
	fmt.Fprintln(a.stdout, bin.Content)
}

func newBinCreateCmd(a *app) *cobra.Command {
	var title, content, expire string
	var files []string

	cmd := &cobra.Command{
		Use:   "create --title T [--content C] [--file F]... [--expire 1d]",
		Short: "Create a paste",
		Long:  "Create a paste. Content is read from stdin when --content is omitted and stdin is piped.",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, args []string) error {
			if title == "" {
				return usagef("--title is required")
			}
			if err := validateExpire(expire); err != nil {
				return err
			}

			if !cmd.Flags().Changed("content") {
				if a.stdinIsTerminal() {
					return usagef("provide --content or pipe content on stdin")
				}
				data, err := io.ReadAll(a.stdin)
				if err != nil {
					return fmt.Errorf("can't read stdin: %w", err)
				}
				content = string(data)
			}

			if err := checkFiles(files); err != nil {
				return err
			}

			client, err := a.client()
			if err != nil {
				return err
			}

			in := api.CreateBin{Title: title, Content: content, Expire: expire, Files: files}
			progress, finish := a.uploadProgress(true)
			bin, err := client.CreateBin(in, progress)
			finish(err)
			if err != nil {
				return err
			}

			fmt.Fprintf(a.stdout, "created bin %d\n", bin.ID)
			fmt.Fprintf(a.stdout, "%s/bin/%d/show\n", client.Server, bin.ID)
			return nil
		},
	}
	cmd.Flags().StringVar(&title, "title", "", "title (required)")
	cmd.Flags().StringVar(&content, "content", "", "content (default: read from stdin)")
	cmd.Flags().StringArrayVar(&files, "file", nil, "file to attach, repeatable")
	cmd.Flags().StringVar(&expire, "expire", "1d", "time until expiry: <n>m, <n>h or <n>d")
	return cmd
}

// checkFiles makes sure every path is a readable regular file before
// anything is sent.
func checkFiles(paths []string) error {
	for _, path := range paths {
		info, err := os.Stat(path)
		if err != nil {
			return fmt.Errorf("can't read %s: %w", path, errors.Unwrap(err))
		}
		if !info.Mode().IsRegular() {
			return fmt.Errorf("%s is not a regular file", path)
		}
	}
	return nil
}

// uploadProgress prints one line per file: "uploading name (size)... done".
// With doneWhenSent, a file is done once sent, which suits several files in
// one request. Otherwise the line ends when finish is called with the
// request's error.
func (a *app) uploadProgress(doneWhenSent bool) (*api.Progress, func(error)) {
	open := false
	progress := &api.Progress{
		Start: func(name string, size int64) {
			fmt.Fprintf(a.stdout, "uploading %s (%s)... ", name, output.Size(size))
			open = true
		},
		Done: func(string) {
			if doneWhenSent {
				fmt.Fprintln(a.stdout, "done")
				open = false
			}
		},
	}
	finish := func(err error) {
		if open {
			if err != nil {
				fmt.Fprintln(a.stdout, "failed")
			} else {
				fmt.Fprintln(a.stdout, "done")
			}
			open = false
		}
	}
	return progress, finish
}

func newBinEditCmd(a *app) *cobra.Command {
	var title, content, expire string

	cmd := &cobra.Command{
		Use:   "edit <id> [--title T] [--content C] [--expire E]",
		Short: "Change a paste's title, content or expiry",
		Long:  "Change a paste's title, content or expiry. --expire extends the current expiry.",
		Args:  cobra.ExactArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			var in api.UpdateBin
			flags := cmd.Flags()
			if flags.Changed("title") {
				in.Title = &title
			}
			if flags.Changed("content") {
				in.Content = &content
			}
			if flags.Changed("expire") {
				if err := validateExpire(expire); err != nil {
					return err
				}
				in.Expire = &expire
			}
			if in == (api.UpdateBin{}) {
				return usagef("nothing to change, pass --title, --content or --expire")
			}

			client, err := a.client()
			if err != nil {
				return err
			}
			bin, err := client.UpdateBin(args[0], in)
			if err != nil {
				return notFound(err, "bin", args[0])
			}
			fmt.Fprintf(a.stdout, "updated bin %d, expires %s\n", bin.ID, output.Time(bin.ExpireAt.Time))
			return nil
		},
	}
	cmd.Flags().StringVar(&title, "title", "", "new title")
	cmd.Flags().StringVar(&content, "content", "", "new content")
	cmd.Flags().StringVar(&expire, "expire", "", "extend the expiry by <n>m, <n>h or <n>d")
	return cmd
}

func newBinDeleteCmd(a *app) *cobra.Command {
	var yes bool

	cmd := &cobra.Command{
		Use:   "delete <id>",
		Short: "Delete a paste",
		Args:  cobra.ExactArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			id := args[0]
			client, err := a.client()
			if err != nil {
				return err
			}
			if !yes {
				ok, err := a.confirm(fmt.Sprintf("Delete bin %s?", id))
				if err != nil {
					return err
				}
				if !ok {
					return errors.New("cancelled")
				}
			}
			if err := client.DeleteBin(id); err != nil {
				return notFound(err, "bin", id)
			}
			fmt.Fprintf(a.stdout, "deleted bin %s\n", id)
			return nil
		},
	}
	cmd.Flags().BoolVarP(&yes, "yes", "y", false, "don't ask for confirmation")
	return cmd
}

func newBinDownloadCmd(a *app) *cobra.Command {
	var dir string
	var force bool

	cmd := &cobra.Command{
		Use:   "download <id> [name]",
		Short: "Download one file of a paste by name, or all of them",
		Args:  cobra.RangeArgs(1, 2),
		RunE: func(cmd *cobra.Command, args []string) error {
			id := args[0]
			client, err := a.client()
			if err != nil {
				return err
			}
			bin, err := client.GetBin(id)
			if err != nil {
				return notFound(err, "bin", id)
			}

			files, err := pickFiles(bin, args[1:])
			if err != nil {
				return err
			}

			targets := make([]string, len(files))
			for i, f := range files {
				target, err := downloadTarget(dir, f.Name, force)
				if err != nil {
					return err
				}
				targets[i] = target
			}

			for i, f := range files {
				if err := downloadFile(client, f.URL, targets[i]); err != nil {
					return fmt.Errorf("%s: %w", f.Name, err)
				}
				fmt.Fprintf(a.stdout, "downloaded %s\n", targets[i])
			}
			return nil
		},
	}
	cmd.Flags().StringVarP(&dir, "output", "o", ".", "directory to save into")
	cmd.Flags().BoolVarP(&force, "force", "f", false, "overwrite existing files")
	return cmd
}

func pickFiles(bin api.Bin, names []string) ([]api.BinFile, error) {
	if len(bin.Files) == 0 {
		return nil, fmt.Errorf("bin %d has no files", bin.ID)
	}
	if len(names) == 0 {
		return bin.Files, nil
	}
	for _, f := range bin.Files {
		if f.Name == names[0] {
			return []api.BinFile{f}, nil
		}
	}
	return nil, fmt.Errorf("bin %d has no file named %q", bin.ID, names[0])
}

// downloadTarget returns where a file will be saved, refusing names that
// would escape dir and existing files unless force is set.
func downloadTarget(dir, name string, force bool) (string, error) {
	base := filepath.Base(name)
	if base != name || base == "." || base == ".." || base == string(filepath.Separator) {
		return "", fmt.Errorf("refusing to save file with unsafe name %q", name)
	}

	info, err := os.Stat(dir)
	if err != nil || !info.IsDir() {
		return "", fmt.Errorf("%s is not a directory", dir)
	}

	target := filepath.Join(dir, base)
	if _, err := os.Lstat(target); err == nil && !force {
		return "", fmt.Errorf("%s already exists, use -f to overwrite", target)
	} else if err != nil && !errors.Is(err, fs.ErrNotExist) {
		return "", err
	}
	return target, nil
}

// downloadFile streams into a temp file next to target and renames it on
// success, so a failed download leaves nothing behind.
func downloadFile(client *api.Client, url, target string) error {
	tmp, err := os.CreateTemp(filepath.Dir(target), ".hexa-download-*")
	if err != nil {
		return err
	}
	defer os.Remove(tmp.Name())

	if err := client.Download(url, tmp); err != nil {
		tmp.Close()
		return err
	}
	if err := tmp.Close(); err != nil {
		return err
	}
	if err := os.Chmod(tmp.Name(), 0o644); err != nil {
		return err
	}
	return os.Rename(tmp.Name(), target)
}
