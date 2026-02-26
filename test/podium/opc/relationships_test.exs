defmodule Podium.OPC.RelationshipsTest do
  use ExUnit.Case, async: true

  alias Podium.OPC.{Relationships, Constants}

  describe "new/0" do
    test "creates empty relationships" do
      rels = Relationships.new()
      assert rels.rels == []
      assert rels.next_id == 1
    end
  end

  describe "from_list/1" do
    test "creates from existing rels with correct next_id" do
      rels =
        Relationships.from_list([
          {"rId1", Constants.rt(:slide_master), "slideMasters/slideMaster1.xml"},
          {"rId3", Constants.rt(:theme), "theme/theme1.xml"}
        ])

      assert length(rels.rels) == 2
      assert rels.next_id == 4
    end
  end

  describe "add/3" do
    test "adds a relationship and returns the rId" do
      {rels, rid} =
        Relationships.new() |> Relationships.add(Constants.rt(:slide), "slides/slide1.xml")

      assert rid == "rId1"
      assert length(rels.rels) == 1
      assert rels.next_id == 2
    end

    test "increments rId for each addition" do
      {rels, rid1} =
        Relationships.new()
        |> Relationships.add(Constants.rt(:slide), "slides/slide1.xml")

      {_rels, rid2} = Relationships.add(rels, Constants.rt(:slide), "slides/slide2.xml")

      assert rid1 == "rId1"
      assert rid2 == "rId2"
    end
  end

  describe "from_xml/1" do
    test "parses internal relationships" do
      xml = """
      <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
      <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="slideMasters/slideMaster1.xml"/>
        <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="theme/theme1.xml"/>
      </Relationships>
      """

      rels = Relationships.from_xml(xml)

      assert length(rels.rels) == 2
      assert rels.next_id == 3

      assert {"rId1", _, "slideMasters/slideMaster1.xml"} = Enum.at(rels.rels, 0)
      assert {"rId2", _, "theme/theme1.xml"} = Enum.at(rels.rels, 1)
    end

    test "parses external relationships with TargetMode" do
      xml = """
      <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
      <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/hyperlink" Target="https://example.com" TargetMode="External"/>
        <Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide1.xml"/>
      </Relationships>
      """

      rels = Relationships.from_xml(xml)

      assert length(rels.rels) == 2
      assert rels.next_id == 3

      # External relationship stored as 4-tuple
      assert {"rId1", _, "https://example.com", true} = Enum.at(rels.rels, 0)
      # Internal relationship stored as 3-tuple
      assert {"rId2", _, "slides/slide1.xml"} = Enum.at(rels.rels, 1)
    end

    test "computes next_id from highest rId" do
      xml = """
      <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
      <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Id="rId1" Type="http://example.com/type" Target="a.xml"/>
        <Relationship Id="rId5" Type="http://example.com/type" Target="b.xml"/>
        <Relationship Id="rId3" Type="http://example.com/type" Target="c.xml"/>
      </Relationships>
      """

      rels = Relationships.from_xml(xml)

      # next_id should be max(1,5,3) + 1 = 6
      assert rels.next_id == 6
    end

    test "handles empty relationships XML" do
      xml = """
      <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
      <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
      </Relationships>
      """

      rels = Relationships.from_xml(xml)

      assert rels.rels == []
      assert rels.next_id == 1
    end

    test "handles empty string" do
      rels = Relationships.from_xml("")

      assert rels.rels == []
      assert rels.next_id == 1
    end

    test "adding to parsed rels continues from correct id" do
      xml = """
      <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
      <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Id="rId1" Type="http://example.com/t" Target="a.xml"/>
        <Relationship Id="rId3" Type="http://example.com/t" Target="b.xml"/>
      </Relationships>
      """

      rels = Relationships.from_xml(xml)
      {rels, rid} = Relationships.add(rels, Constants.rt(:slide), "slides/slide1.xml")

      # Should get rId4 (next after max rId3)
      assert rid == "rId4"
      assert length(rels.rels) == 3
      assert rels.next_id == 5
    end

    test "round-trips from_xml -> to_xml preserves relationships" do
      original_xml = """
      <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
      <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
        <Relationship Id="rId1" Type="#{Constants.rt(:slide_master)}" Target="slideMasters/slideMaster1.xml"/>
        <Relationship Id="rId2" Type="#{Constants.rt(:theme)}" Target="theme/theme1.xml"/>
      </Relationships>
      """

      rels = Relationships.from_xml(original_xml)
      output_xml = Relationships.to_xml(rels)

      assert output_xml =~ ~s(Id="rId1")
      assert output_xml =~ ~s(Id="rId2")
      assert output_xml =~ ~s(Target="slideMasters/slideMaster1.xml")
      assert output_xml =~ ~s(Target="theme/theme1.xml")
    end

    test "round-trips from actual template" do
      {:ok, parts} = Podium.OPC.Package.read_template()
      pres_rels_xml = Map.get(parts, "ppt/_rels/presentation.xml.rels", "")

      rels = Relationships.from_xml(pres_rels_xml)

      # The default template has 6 rels (rId1-rId6)
      assert length(rels.rels) == 6
      assert rels.next_id == 7
    end
  end

  describe "add/4 with external" do
    test "creates external relationship with TargetMode" do
      {rels, rid} =
        Relationships.new()
        |> Relationships.add(Constants.rt(:hyperlink), "https://example.com", true)

      assert rid == "rId1"

      xml = Relationships.to_xml(rels)
      assert xml =~ ~s(TargetMode="External")
      assert xml =~ ~s(Target="https://example.com")
    end
  end

  describe "to_xml/1" do
    test "generates valid relationships XML" do
      {rels, _} =
        Relationships.new()
        |> Relationships.add(Constants.rt(:slide), "slides/slide1.xml")

      xml = Relationships.to_xml(rels)

      assert String.starts_with?(xml, ~s(<?xml version="1.0"))
      assert xml =~ ~s(xmlns="http://schemas.openxmlformats.org/package/2006/relationships")
      assert xml =~ ~s(Id="rId1")
      assert xml =~ ~s(Target="slides/slide1.xml")
    end
  end
end
