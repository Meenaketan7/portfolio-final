defmodule ServerWeb.AcceptLanguageFixtures.Router do
  @moduledoc false

  use ServerWeb, :router

  alias ServerWeb.Plugs.AcceptLanguage

  pipeline :optional_language do
    plug AcceptLanguage, :optional
  end

  pipeline :required_language do
    plug AcceptLanguage, :required
  end

  scope "/", ServerWeb.AcceptLanguageFixtures do
    pipe_through :optional_language

    get "/messages", Controller, :validation
  end

  scope "/", ServerWeb.AcceptLanguageFixtures do
    pipe_through :required_language

    get "/required", Controller, :validation
  end
end
