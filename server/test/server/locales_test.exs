defmodule Server.LocalesTest do
  use ExUnit.Case, async: true

  alias Server.Locales

  test "matches the frontend locale configuration" do
    path = Path.expand("../../../app/project.inlang/settings.json", __DIR__)
    settings = path |> File.read!() |> Jason.decode!()

    assert Locales.default() == settings["baseLocale"]
    assert Enum.sort(Locales.ids()) == Enum.sort(settings["locales"])
  end

  test "resolves Brazilian Portuguese case-insensitively" do
    assert Locales.from_http_tag("PT-br") ==
             {:ok, %{id: "pt-br", http_tag: "pt-BR", gettext_locale: "pt_BR"}}
  end

  test "rejects an unsupported language" do
    assert Locales.from_http_tag("it") == :error
  end

  test "looks up a canonical content locale ID without normalizing it" do
    assert {:ok, %{id: "pt-br", http_tag: "pt-BR", gettext_locale: "pt_BR"}} =
             Locales.fetch("pt-br")

    assert Locales.fetch("pt-BR") == :error
  end
end
