defmodule ServerWeb.Plugs.AcceptLanguageTest do
  use ExUnit.Case, async: true

  import Plug.Conn
  import Plug.Test

  alias Server.Locales
  alias ServerWeb.AcceptLanguageFixtures.Router
  alias ServerWeb.Endpoint
  alias ServerWeb.Plugs.AcceptLanguage

  @translations [
    {"en", "en", "en", "can't be blank", "has invalid format", "is invalid"},
    {"ES", "es", "es", "no puede estar en blanco", "tiene un formato no válido", "no es válido"},
    {" \tPT-br\t", "pt-br", "pt_BR", "não pode ficar em branco", "tem um formato inválido",
     "é inválido"},
    {"de", "de", "de", "darf nicht leer sein", "hat ein ungültiges Format", "ist ungültig"},
    {"fr", "fr", "fr", "ne peut pas être vide", "a un format invalide", "n’est pas valide"},
    {"ja", "ja", "ja", "空欄にはできません", "形式が正しくありません", "値が無効です"}
  ]

  test "localizes validation fields while preserving codes and downstream headers" do
    for {tag, id, catalog, required, invalid_format, invalid} <- @translations do
      assert {:ok, locale} = Locales.fetch(id)

      result =
        conn(:get, "/required")
        |> put_req_header("accept-language", tag)
        |> Router.call(Router.init([]))

      assert result.status == 422
      assert result.assigns.locale == id
      assert Gettext.get_locale(ServerWeb.Gettext) == catalog
      assert get_resp_header(result, "content-language") == [locale.http_tag]
      assert get_resp_header(result, "cache-control") == ["no-store"]
      assert get_resp_header(result, "vary") == ["Origin, Accept-Encoding, Accept-Language"]

      assert %{
               "code" => "validation_failed",
               "errors" => %{
                 "fields" => %{
                   "name" => [%{"code" => "required", "message" => ^required}],
                   "handle" => [%{"code" => "invalid_format", "message" => ^invalid_format}],
                   "profile" => [%{"code" => "invalid", "message" => ^invalid}]
                 }
               }
             } = Jason.decode!(result.resp_body)
    end
  end

  test "defaults to English on a localized route with an optional header" do
    Gettext.put_locale(ServerWeb.Gettext, "ja")

    result = conn(:get, "/messages") |> Router.call(Router.init([]))

    assert result.assigns.locale == "en"
    assert Gettext.get_locale(ServerWeb.Gettext) == "en"
    assert get_resp_header(result, "content-language") == ["en"]

    assert %{"errors" => %{"fields" => %{"name" => [%{"message" => "can't be blank"}]}}} =
             Jason.decode!(result.resp_body)
  end

  test "returns a safe English 400 for missing, repeated, or malformed headers" do
    for headers <- [
          [],
          ["en", "en"],
          ["en,ja"],
          ["en;q=0.9"],
          ["*"],
          [""],
          ["pt_BR"],
          ["en--US"],
          ["z"],
          ["en-x"],
          ["de-1996-1996"],
          ["en-u-ca-gregory-U-nu-latn"],
          [<<255>>]
        ] do
      result = select(headers, :required)

      assert result.halted
      assert result.status == 400
      assert result.assigns == %{request_id: "language-test-request-id"}
      assert get_resp_header(result, "content-language") == ["en"]
      assert get_resp_header(result, "vary") == ["Accept-Language"]

      assert Jason.decode!(result.resp_body) == %{
               "code" => "bad_request",
               "message" => "Bad Request",
               "errors" => %{"detail" => "Bad Request"},
               "requestId" => "language-test-request-id"
             }
    end
  end

  test "returns 406 for well-formed tags outside the registry, without language fallback" do
    for tag <- ["it", "pt-PT", "en-US", "zh-Hant-TW", "x-private", "i-klingon"] do
      result = select([tag], :optional)

      assert result.halted
      assert result.status == 406
      assert get_resp_header(result, "content-language") == ["en"]
      assert get_resp_header(result, "vary") == ["Accept-Language"]

      assert Jason.decode!(result.resp_body) == %{
               "code" => "not_acceptable",
               "message" => "Not Acceptable",
               "errors" => %{"detail" => "Not Acceptable"},
               "requestId" => "language-test-request-id"
             }
    end
  end

  test "preserves an existing Vary language token or wildcard" do
    for values <- [["Origin", "accept-encoding, aCcEpT-LaNgUaGe"], ["*"]] do
      result =
        ["ja"]
        |> select(:required)
        |> prepend_resp_headers(Enum.map(values, &{"vary", &1}))
        |> send_resp(200, "ok")

      assert get_resp_header(result, "vary") == values
    end
  end

  test "adds Vary to a localized 404" do
    result = ["es"] |> select(:required) |> send_resp(404, "")

    assert get_resp_header(result, "content-language") == ["es"]
    assert get_resp_header(result, "vary") == ["Accept-Language"]
  end

  test "isolates locale state between overlapping request processes" do
    supervisor = start_supervised!(Task.Supervisor)
    parent = self()

    requests =
      for {tag, catalog} <- [{"pt-BR", "pt_BR"}, {"ja", "ja"}] do
        request =
          Task.Supervisor.async_nolink(supervisor, fn ->
            selected = select([tag], :required)
            send(parent, {:selected, self()})

            receive do
              :render ->
                {selected.assigns.locale, Gettext.get_locale(ServerWeb.Gettext)}
            end
          end)

        {request, String.downcase(tag, :ascii), catalog}
      end

    for {%Task{pid: pid}, _id, _catalog} <- requests do
      assert_receive {:selected, ^pid}, 1_000
    end

    for {%Task{pid: pid} = request, id, catalog} <- requests do
      send(pid, :render)
      assert Task.await(request) == {id, catalog}
    end
  end

  test "passes a content locale explicitly to spawned work" do
    supervisor = start_supervised!(Task.Supervisor)
    id = select(["pt-BR"], :required).assigns.locale

    task =
      Task.Supervisor.async_nolink(supervisor, fn ->
        {:ok, locale} = Locales.fetch(id)

        Gettext.with_locale(ServerWeb.Gettext, locale.gettext_locale, fn ->
          Gettext.dgettext(ServerWeb.Gettext, "errors", "is invalid")
        end)
      end)

    assert Task.await(task) == "é inválido"
  end

  test "leaves health requests independent of language selection" do
    result =
      conn(:get, "/health/live")
      |> put_req_header("accept-language", "en,unsupported;q=0.9")
      |> Endpoint.call(Endpoint.init([]))

    assert result.status == 200
    assert get_resp_header(result, "content-language") == []
    assert get_resp_header(result, "vary") == []
    refute Map.has_key?(result.assigns, :locale)
  end

  defp select(values, mode) do
    conn(:get, "/")
    |> Map.put(:req_headers, Enum.map(values, &{"accept-language", &1}))
    |> assign(:request_id, "language-test-request-id")
    |> AcceptLanguage.call(AcceptLanguage.init(mode))
  end
end
