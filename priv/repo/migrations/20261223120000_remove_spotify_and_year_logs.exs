defmodule Accumulator.Repo.Migrations.RemoveSpotifyAndYearLogs do
  use Ecto.Migration

  def up do
    drop(table(:spotify))
    drop(table(:year_logs))
  end

  def down do
    create table(:spotify) do
      add(:type, :string, null: false)
      add(:data, :text, null: false)
      add(:expire_at, :utc_datetime, null: false)
      timestamps(created_at: false)
    end

    create table(:year_logs) do
      add(:text, :text)
      add(:logged_on, :date, null: false)
      timestamps(updated_at: false)
    end

    create(unique_index(:year_logs, [:logged_on]))
  end
end
