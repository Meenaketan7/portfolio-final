defmodule ServerWeb.Plugs.AcceptLanguage do
  @moduledoc "Selects a locale from one explicit Accept-Language tag."
  @behaviour Plug

  import Plug.Conn

  alias Plug.Conn.Utils
  alias Server.Locales
  alias ServerWeb.Errors.ErrorJSON

  @accept_language "accept-language"
  @optional_whitespace ~r/\A[ \t]+|[ \t]+\z/

  # RFC 5646 syntax, including private-use and irregular grandfathered tags.
  @language_tag ~r/
    \A(?:
      (?:[a-z]{2,3}(?:-[a-z]{3}){0,3}|[a-z]{4,8}) # language and extlang
      (?:-[a-z]{4})?                           # script
      (?:-(?:[a-z]{2}|[0-9]{3}))?              # region
      (?<variants>(?:-(?:[a-z0-9]{5,8}|[0-9][a-z0-9]{3}))*)
      (?<extensions>(?:-[0-9a-wy-z](?:-[a-z0-9]{2,8})+)*)
      (?:-x(?:-[a-z0-9]{1,8})+)?
      | x(?:-[a-z0-9]{1,8})+
      | en-gb-oed
      | i-(?:ami|bnn|default|enochian|hak|klingon|lux|mingo|navajo|pwn|tao|tay|tsu)
      | sgn-(?:be-fr|be-nl|ch-de)
    )\z
  /ix

  @impl true
  def init(mode) when mode in [:optional, :required], do: mode

  @impl true
  def call(conn, mode) do
    conn = register_before_send(conn, &vary_on_language/1)

    case get_req_header(conn, @accept_language) do
      [] when mode == :optional -> select_locale(conn, Locales.default())
      [header] -> select_locale(conn, Regex.replace(@optional_whitespace, header, ""))
      _ -> reject(conn, 400)
    end
  end

  defp select_locale(conn, tag) do
    case Locales.from_http_tag(tag) do
      {:ok, locale} -> apply_locale(conn, locale)
      :error -> reject(conn, if(language_tag?(tag), do: 406, else: 400))
    end
  end

  defp language_tag?(tag) do
    case Regex.named_captures(@language_tag, tag) do
      %{"variants" => variants, "extensions" => extensions} ->
        variant_subtags = String.split(String.downcase(variants, :ascii), "-", trim: true)

        singletons =
          extensions
          |> String.downcase(:ascii)
          |> String.split("-", trim: true)
          |> Enum.filter(&(byte_size(&1) == 1))

        Enum.uniq(variant_subtags) == variant_subtags and Enum.uniq(singletons) == singletons

      nil ->
        false
    end
  end

  defp apply_locale(conn, locale) do
    Gettext.put_locale(ServerWeb.Gettext, locale.gettext_locale)

    conn
    |> assign(:locale, locale.id)
    |> put_resp_header("content-language", locale.http_tag)
  end

  defp reject(conn, status) do
    response =
      Gettext.with_locale(ServerWeb.Gettext, "en", fn ->
        ErrorJSON.render("#{status}.json", conn.assigns)
      end)

    conn
    |> put_resp_header("content-language", "en")
    |> put_resp_content_type("application/json")
    |> send_resp(status, Jason.encode!(response))
    |> halt()
  end

  defp vary_on_language(conn) do
    fields = conn |> get_resp_header("vary") |> Enum.flat_map(&Utils.list/1)

    if Enum.any?(fields, &(String.downcase(&1, :ascii) in [@accept_language, "*"])) do
      conn
    else
      conn
      |> delete_resp_header("vary")
      |> put_resp_header("vary", Enum.join(fields ++ ["Accept-Language"], ", "))
    end
  end
end
