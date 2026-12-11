package cmd

import (
	"errors"
	"fmt"
	"strconv"

	"github.com/spf13/cobra"

	"hexa/internal/api"
	"hexa/internal/output"
)

func newPhotoCmd(a *app) *cobra.Command {
	cmd := groupCmd("photo", "Manage photos")
	cmd.AddCommand(
		newPhotoListCmd(a),
		newPhotoUploadCmd(a),
		newPhotoEditCmd(a),
		newPhotoDeleteCmd(a),
	)
	return cmd
}

func deref(s *string) string {
	if s == nil {
		return ""
	}
	return *s
}

func newPhotoListCmd(a *app) *cobra.Command {
	var asJSON bool

	cmd := &cobra.Command{
		Use:   "list",
		Short: "List photos",
		Args:  cobra.NoArgs,
		RunE: func(cmd *cobra.Command, args []string) error {
			client, err := a.client()
			if err != nil {
				return err
			}
			photos, err := client.ListPhotos()
			if err != nil {
				return err
			}
			if asJSON {
				return output.JSON(a.stdout, photos)
			}

			rows := make([][]string, len(photos))
			for i, p := range photos {
				rows[i] = []string{
					strconv.FormatInt(p.ID, 10),
					output.Time(p.TakenAt.Time),
					output.Cell(deref(p.Place), 30),
					output.Cell(deref(p.Caption), 50),
				}
			}
			return output.Table(a.stdout, []string{"ID", "TAKEN", "PLACE", "CAPTION"}, rows)
		},
	}
	cmd.Flags().BoolVar(&asJSON, "json", false, "print JSON")
	return cmd
}

func photoDetails(cmd *cobra.Command, caption, place *string) api.PhotoDetails {
	var details api.PhotoDetails
	if cmd.Flags().Changed("caption") {
		details.Caption = caption
	}
	if cmd.Flags().Changed("place") {
		details.Place = place
	}
	return details
}

func newPhotoUploadCmd(a *app) *cobra.Command {
	var caption, place string

	cmd := &cobra.Command{
		Use:   "upload <file>...",
		Short: "Upload photos (.jpg, .jpeg, .png, .webp)",
		Long:  "Upload photos, one request per file. Caption and place apply to every file. Continues past failures.",
		Args:  cobra.MinimumNArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			client, err := a.client()
			if err != nil {
				return err
			}
			details := photoDetails(cmd, &caption, &place)

			uploaded, failed := 0, 0
			for _, path := range args {
				err := a.uploadPhoto(client, path, details)
				if err == nil {
					uploaded++
					continue
				}
				if api.IsStatus(err, 401) {
					return err
				}
				failed++
				fmt.Fprintf(a.stderr, "error: %s: %s\n", path, describe(err))
			}

			if len(args) > 1 {
				fmt.Fprintf(a.stdout, "%d uploaded, %d failed\n", uploaded, failed)
			}
			if failed > 0 {
				return exitError{code: 1}
			}
			return nil
		},
	}
	cmd.Flags().StringVar(&caption, "caption", "", "caption for every photo")
	cmd.Flags().StringVar(&place, "place", "", "place for every photo")
	return cmd
}

func (a *app) uploadPhoto(client *api.Client, path string, details api.PhotoDetails) error {
	if err := checkFiles([]string{path}); err != nil {
		return err
	}

	progress, finish := a.uploadProgress(false)
	_, err := client.UploadPhoto(path, details, progress)
	finish(err)
	return err
}

func newPhotoEditCmd(a *app) *cobra.Command {
	var caption, place string

	cmd := &cobra.Command{
		Use:   "edit <id> [--caption C] [--place P]",
		Short: "Change a photo's caption or place",
		Args:  cobra.ExactArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			details := photoDetails(cmd, &caption, &place)
			if details == (api.PhotoDetails{}) {
				return usagef("nothing to change, pass --caption or --place")
			}

			client, err := a.client()
			if err != nil {
				return err
			}
			photo, err := client.UpdatePhoto(args[0], details)
			if err != nil {
				return notFound(err, "photo", args[0])
			}
			fmt.Fprintf(a.stdout, "updated photo %d\n", photo.ID)
			return nil
		},
	}
	cmd.Flags().StringVar(&caption, "caption", "", "new caption")
	cmd.Flags().StringVar(&place, "place", "", "new place")
	return cmd
}

func newPhotoDeleteCmd(a *app) *cobra.Command {
	var yes bool

	cmd := &cobra.Command{
		Use:   "delete <id>",
		Short: "Delete a photo",
		Args:  cobra.ExactArgs(1),
		RunE: func(cmd *cobra.Command, args []string) error {
			id := args[0]
			client, err := a.client()
			if err != nil {
				return err
			}
			if !yes {
				ok, err := a.confirm(fmt.Sprintf("Delete photo %s?", id))
				if err != nil {
					return err
				}
				if !ok {
					return errors.New("cancelled")
				}
			}
			if err := client.DeletePhoto(id); err != nil {
				return notFound(err, "photo", id)
			}
			fmt.Fprintf(a.stdout, "deleted photo %s\n", id)
			return nil
		},
	}
	cmd.Flags().BoolVarP(&yes, "yes", "y", false, "don't ask for confirmation")
	return cmd
}
