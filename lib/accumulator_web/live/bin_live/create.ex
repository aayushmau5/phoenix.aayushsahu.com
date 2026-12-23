defmodule AccumulatorWeb.BinLive.Create do
  use AccumulatorWeb, :live_view

  alias Accumulator.{Pastes, Pastes.Paste}

  @max_file_entries 20
  @max_file_size 5_000_000_00

  @impl true
  def render(assigns) do
    ~H"""
    <div>
      <.back navigate={~p"/bin"}>LiveBin</.back>

      <div :if={@shared} id="bin-share" phx-hook="BinShare" class="hidden"></div>

      <h1>Create a paste</h1>
      <.simple_form for={@form} id="paste_form" phx-submit="add_paste" phx-change="validate_paste">
        <.input field={@form[:title]} type="text" id="paste_title" label="Title" required />
        <.input
          field={@form[:content]}
          type="textarea"
          id="paste_content"
          label="Content"
          data-attrs="style"
          phx-hook="MaintainAttrs"
          required
        />

        <.file_upload label="Files" upload={@uploads.files} />

        <div class="grid grid-cols-2 gap-4">
          <.input
            field={@form[:time_duration]}
            type="number"
            id="paste_expire_duration"
            label="Expires in"
            required
          />
          <.input
            field={@form[:time_type]}
            type="select"
            id="paste_expire_type"
            label="Unit"
            options={["minute", "hour", "day"]}
            required
          />
        </div>
        <:actions>
          <.button disabled={@submit_disabled} phx-disable-with="Saving...">
            Save
          </.button>
        </:actions>
      </.simple_form>
    </div>
    """
  end

  @impl true
  def mount(params, _session, socket) do
    paste_form = %Paste{} |> Paste.changeset() |> to_form

    {:ok,
     socket
     |> assign(
       page_title: "Create | LiveBin",
       form: paste_form,
       submit_disabled: true,
       shared: Map.has_key?(params, "shared")
     )
     |> allow_upload(:files,
       accept: :any,
       max_entries: @max_file_entries,
       max_file_size: @max_file_size
     )}
  end

  @impl true
  def handle_event("validate_paste", %{"paste" => paste_params}, socket) do
    paste_changeset = %Paste{} |> Paste.changeset(paste_params)

    paste_form =
      paste_changeset
      |> Map.put(:action, :validate)
      |> to_form

    {:noreply, assign(socket, form: paste_form, submit_disabled: !paste_changeset.valid?)}
  end

  @impl true
  def handle_event("cancel-upload", %{"ref" => ref}, socket) do
    {:noreply, cancel_upload(socket, :files, ref)}
  end

  @impl true
  def handle_event("add_paste", %{"paste" => paste_params}, socket) do
    uploads =
      consume_uploaded_entries(socket, :files, fn %{path: path}, entry ->
        {:postpone, %{path: path, filename: entry.client_name, content_type: entry.client_type}}
      end)

    socket =
      case Pastes.create_paste_with_files(paste_params, uploads) do
        {:ok, _paste} -> push_navigate(socket, to: ~p"/bin")
        {:error, changeset} -> assign(socket, form: to_form(changeset))
      end

    {:noreply, socket}
  end
end
