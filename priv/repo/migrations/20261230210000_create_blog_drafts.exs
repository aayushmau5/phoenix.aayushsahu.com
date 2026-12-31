defmodule Accumulator.Repo.Migrations.CreateBlogDrafts do
  use Ecto.Migration

  def change do
    create table(:blog_drafts, primary_key: false) do
      add(:id, :uuid, primary_key: true)
      add(:title, :text, null: false)
      add(:body, :text, null: false)
      add(:revision, :bigint, null: false)
      timestamps(type: :utc_datetime_usec)
    end
  end
end
