defmodule NexoFocoWeb.ErrorJSONTest do
  use NexoFocoWeb.ConnCase, async: true

  test "renders 404" do
    assert NexoFocoWeb.ErrorJSON.render("404.json", %{}) == %{errors: %{detail: "Not Found"}}
  end

  test "renders 500" do
    assert NexoFocoWeb.ErrorJSON.render("500.json", %{}) ==
             %{errors: %{detail: "Internal Server Error"}}
  end
end
