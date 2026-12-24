defmodule Nunki.StateFileTest do
  @moduledoc "What Nunki does with a `state.json` it cannot use: it keeps it."

  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias Nunki.Store

  setup do
    dir = Path.join(System.tmp_dir!(), "nunki-state-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf(dir) end)
    {:ok, dir: dir, path: Path.join(dir, "state.json")}
  end

  defp start(path) do
    name = :"store_#{System.unique_integer([:positive])}"
    pid = start_supervised!({Store, name: name, path: path}, id: name)
    :sys.get_state(pid).data
  end

  defp aside(dir), do: Path.wildcard(Path.join(dir, "state.json.broken-*"))

  test "none there is a first start", %{dir: dir, path: path} do
    assert start(path)["tournaments"] == %{}
    assert File.regular?(path)
    assert aside(dir) == []
  end

  test "one that is there and cannot be read is put aside, not written over", %{
    dir: dir,
    path: path
  } do
    # A folder of that name: there, and unreadable on every system and for
    # every user, root included.
    File.mkdir_p!(path)
    File.write!(Path.join(path, "inside"), "kept")

    log = capture_log(fn -> assert start(path)["tournaments"] == %{} end)

    assert log =~ "put aside"
    assert [aside] = aside(dir)
    assert File.read!(Path.join(aside, "inside")) == "kept"
    assert File.regular?(path)
  end

  test "one that is only held for a moment is read after all", %{dir: dir, path: path} do
    File.mkdir_p!(path)

    Task.start(fn ->
      Process.sleep(300)
      File.rmdir!(path)
      File.write!(path, Jason.encode!(%{"device_id" => "the-old-one"}))
    end)

    assert start(path)["device_id"] == "the-old-one"
    assert aside(dir) == []
  end

  test "one that is not JSON is put aside", %{dir: dir, path: path} do
    File.write!(path, "{half")
    capture_log(fn -> assert start(path)["tournaments"] == %{} end)
    assert [aside] = aside(dir)
    assert File.read!(aside) == "{half"
  end
end
