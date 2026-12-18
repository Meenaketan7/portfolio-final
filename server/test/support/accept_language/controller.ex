defmodule ServerWeb.AcceptLanguageFixtures.Controller do
  @moduledoc false

  use ServerWeb, :controller

  alias ServerWeb.Errors.ErrorJSON

  def validation(conn, _params) do
    changeset =
      {%{}, %{name: :string, handle: :string, profile: :string}}
      |> Ecto.Changeset.cast(%{}, [:name, :handle, :profile])
      |> Ecto.Changeset.validate_required([:name])
      |> Ecto.Changeset.add_error(:handle, "unsafe value", validation: :format)
      |> Ecto.Changeset.add_error(:profile, "unsafe value")

    conn
    |> put_resp_header("vary", "Accept-Encoding")
    |> prepend_resp_headers([{"vary", "Origin"}])
    |> put_resp_header("cache-control", "no-store")
    |> put_status(:unprocessable_entity)
    |> json(ErrorJSON.render("422.json", Map.put(conn.assigns, :changeset, changeset)))
  end
end
