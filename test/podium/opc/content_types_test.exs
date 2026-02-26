defmodule Podium.OPC.ContentTypesTest do
  use ExUnit.Case, async: true

  alias Podium.OPC.ContentTypes
  alias Podium.OPC.Constants

  describe "from_template/0" do
    test "includes standard defaults" do
      ct = ContentTypes.from_template()

      assert ct.defaults["xml"] == Constants.ct(:xml)
      assert ct.defaults["rels"] == Constants.ct(:rels)
      assert ct.defaults["jpeg"] == Constants.ct(:jpeg)
    end

    test "includes standard overrides" do
      ct = ContentTypes.from_template()

      assert ct.overrides["/ppt/presentation.xml"] == Constants.ct(:presentation)
      assert ct.overrides["/ppt/slideMasters/slideMaster1.xml"] == Constants.ct(:slide_master)
      assert ct.overrides["/ppt/theme/theme1.xml"] == Constants.ct(:theme)
    end
  end

  describe "add_override/3" do
    test "adds a new override entry" do
      ct =
        ContentTypes.from_template()
        |> ContentTypes.add_override("/ppt/slides/slide1.xml", Constants.ct(:slide))

      assert ct.overrides["/ppt/slides/slide1.xml"] == Constants.ct(:slide)
    end
  end

  describe "from_parts/1" do
    test "parses defaults and overrides from content types XML" do
      xml = """
      <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
      <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
        <Default Extension="xml" ContentType="application/xml"/>
        <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
        <Default Extension="jpeg" ContentType="image/jpeg"/>
        <Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/>
        <Override PartName="/ppt/slides/slide1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>
      </Types>
      """

      parts = %{"[Content_Types].xml" => xml}
      ct = ContentTypes.from_parts(parts)

      assert ct.defaults["xml"] == "application/xml"
      assert ct.defaults["rels"] == "application/vnd.openxmlformats-package.relationships+xml"
      assert ct.defaults["jpeg"] == "image/jpeg"
      assert map_size(ct.defaults) == 3

      assert ct.overrides["/ppt/presentation.xml"] ==
               "application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"

      assert ct.overrides["/ppt/slides/slide1.xml"] ==
               "application/vnd.openxmlformats-officedocument.presentationml.slide+xml"

      assert map_size(ct.overrides) == 2
    end

    test "parses empty content types XML" do
      xml = """
      <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
      <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
      </Types>
      """

      parts = %{"[Content_Types].xml" => xml}
      ct = ContentTypes.from_parts(parts)

      assert ct.defaults == %{}
      assert ct.overrides == %{}
    end

    test "handles binary content (charlist from zip)" do
      xml =
        ~c'<?xml version="1.0"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="png" ContentType="image/png"/></Types>'

      parts = %{"[Content_Types].xml" => xml}
      ct = ContentTypes.from_parts(parts)

      assert ct.defaults["png"] == "image/png"
    end

    test "round-trips with default template" do
      # Read the actual default template and parse its content types
      {:ok, parts} = Podium.OPC.Package.read_template()
      ct = ContentTypes.from_parts(parts)

      # Should have the same defaults as from_template/0
      template_ct = ContentTypes.from_template()
      assert ct.defaults["xml"] == template_ct.defaults["xml"]
      assert ct.defaults["rels"] == template_ct.defaults["rels"]

      # Should have presentation override
      assert ct.overrides["/ppt/presentation.xml"] == Constants.ct(:presentation)
    end

    test "raises on missing [Content_Types].xml key" do
      assert_raise KeyError, fn ->
        ContentTypes.from_parts(%{})
      end
    end
  end

  describe "add_default/3" do
    test "adds a new default extension entry" do
      ct =
        ContentTypes.from_template()
        |> ContentTypes.add_default("png", Constants.ct(:png))

      assert ct.defaults["png"] == Constants.ct(:png)
    end
  end

  describe "to_xml/1" do
    test "generates valid content types XML" do
      xml = ContentTypes.from_template() |> ContentTypes.to_xml()

      assert String.starts_with?(xml, ~s(<?xml version="1.0"))
      assert xml =~ ~s(xmlns="http://schemas.openxmlformats.org/package/2006/content-types")
      assert xml =~ ~s(Extension="xml")
      assert xml =~ ~s(PartName="/ppt/presentation.xml")
    end
  end
end
