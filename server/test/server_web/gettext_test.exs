defmodule ServerWeb.GettextTest do
  use ExUnit.Case, async: true

  alias Server.Locales

  @plural_indices %{
    "en" => [1, 0, 1],
    "es" => [1, 0, 1],
    "pt_BR" => [0, 0, 1],
    "de" => [1, 0, 1],
    "fr" => [0, 0, 1],
    "ja" => [0, 0, 0]
  }

  test "compiles a catalog for every locale in the registry" do
    catalogs =
      for id <- Locales.ids() do
        assert {:ok, locale} = Locales.fetch(id)
        locale.gettext_locale
      end

    assert Enum.sort(Gettext.known_locales(ServerWeb.Gettext)) == Enum.sort(catalogs)
  end

  test "uses English source text and interpolates missing singular and plural messages" do
    for catalog <- Map.keys(@plural_indices) do
      Gettext.with_locale(ServerWeb.Gettext, catalog, fn ->
        assert Gettext.dgettext(ServerWeb.Gettext, "errors", "must be greater than %{number}",
                 number: 3
               ) == "must be greater than 3"

        for {count, expected} <- [{1, "1 issue"}, {2, "2 issues"}] do
          assert Gettext.dngettext(
                   ServerWeb.Gettext,
                   "errors",
                   "%{count} issue",
                   "%{count} issues",
                   count
                 ) ==
                   expected
        end
      end)
    end
  end

  test "catalog headers select the expected plural forms" do
    for {locale, expected} <- @plural_indices do
      path = Path.expand("../../priv/gettext/#{locale}/LC_MESSAGES/errors.po", __DIR__)
      catalog = Expo.PO.parse_file!(path)
      assert Expo.Messages.get_header(catalog, "language") == [locale]

      header =
        case Expo.Messages.get_header(catalog, "plural-forms") do
          [] -> Gettext.Plural.plural_forms_header(locale)
          [header] -> header
        end

      assert {:ok, forms} = Expo.PluralForms.parse(header)
      assert Enum.map(0..2, &Expo.PluralForms.index(forms, &1)) == expected
    end
  end
end
