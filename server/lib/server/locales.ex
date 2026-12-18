defmodule Server.Locales do
  @moduledoc "Defines the content IDs, HTTP tags, and Gettext locales supported by the API."

  @type locale :: %{id: String.t(), http_tag: String.t(), gettext_locale: String.t()}

  @default "en"
  @locales %{
    "en" => %{http_tag: "en", gettext_locale: "en"},
    "es" => %{http_tag: "es", gettext_locale: "es"},
    "pt-br" => %{http_tag: "pt-BR", gettext_locale: "pt_BR"},
    "de" => %{http_tag: "de", gettext_locale: "de"},
    "fr" => %{http_tag: "fr", gettext_locale: "fr"},
    "ja" => %{http_tag: "ja", gettext_locale: "ja"}
  }

  @spec default() :: String.t()
  def default, do: @default

  @spec ids() :: [String.t()]
  def ids, do: Map.keys(@locales)

  @spec from_http_tag(String.t()) :: {:ok, locale()} | :error
  def from_http_tag(tag), do: fetch(String.downcase(tag, :ascii))

  @spec fetch(String.t()) :: {:ok, locale()} | :error
  def fetch(id) do
    with {:ok, locale} <- Map.fetch(@locales, id) do
      {:ok, Map.put(locale, :id, id)}
    end
  end
end
