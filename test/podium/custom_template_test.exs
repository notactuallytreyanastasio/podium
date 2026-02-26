defmodule Podium.CustomTemplateTest do
  use ExUnit.Case, async: true

  alias Podium.Test.PptxHelpers
  alias Podium.OPC.Constants

  @default_template_path "priv/templates/default.pptx"

  describe "Presentation.new/1 with template option" do
    test "loads custom template and parses content types" do
      prs = Podium.new(template: @default_template_path)

      assert %Podium.Presentation{} = prs
      assert prs.content_types != nil
      assert is_map(prs.content_types.defaults)
      assert is_map(prs.content_types.overrides)
    end

    test "loads custom template and parses pres rels" do
      prs = Podium.new(template: @default_template_path)

      assert prs.pres_rels != nil
      assert is_list(prs.pres_rels.rels)
      assert prs.pres_rels.next_id > 0
    end

    test "stores original presentation XML" do
      prs = Podium.new(template: @default_template_path)

      assert prs.original_presentation_xml != nil
      assert is_binary(prs.original_presentation_xml)
      assert prs.original_presentation_xml =~ "<p:presentation"
    end

    test "parses slide dimensions from template" do
      prs = Podium.new(template: @default_template_path)

      # Default template is 4:3 (9,144,000 x 6,858,000)
      assert prs.slide_width == 9_144_000
      assert prs.slide_height == 6_858_000
    end

    test "stores template_width from parsed dimensions" do
      prs = Podium.new(template: @default_template_path)

      assert prs.template_width == 9_144_000
    end

    test "allows overriding slide dimensions with template" do
      prs =
        Podium.new(
          template: @default_template_path,
          slide_width: 12_192_000,
          slide_height: 6_858_000
        )

      assert prs.slide_width == 12_192_000
      assert prs.slide_height == 6_858_000
    end

    test "starts with empty slides list" do
      prs = Podium.new(template: @default_template_path)

      assert prs.slides == []
    end

    test "template_parts are loaded" do
      prs = Podium.new(template: @default_template_path)

      assert is_map(prs.template_parts)
      assert map_size(prs.template_parts) > 0
    end

    test "without template option uses default behavior" do
      prs = Podium.new()

      assert prs.original_presentation_xml == nil
      assert prs.template_width == nil
      # Default is 16:9
      assert prs.slide_width == 12_192_000
      assert prs.slide_height == 6_858_000
    end
  end

  describe "slide stripping" do
    test "strips existing slides from template parts" do
      prs = Podium.new(template: @default_template_path)

      # No slide parts should remain
      slide_parts =
        prs.template_parts
        |> Map.keys()
        |> Enum.filter(&Regex.match?(~r{^ppt/slides/slide\d+\.xml$}, &1))

      assert slide_parts == []
    end

    test "strips slide rels from template parts" do
      prs = Podium.new(template: @default_template_path)

      slide_rels =
        prs.template_parts
        |> Map.keys()
        |> Enum.filter(&Regex.match?(~r{^ppt/slides/_rels/slide\d+\.xml\.rels$}, &1))

      assert slide_rels == []
    end

    test "strips chart parts from template parts" do
      prs = Podium.new(template: @default_template_path)

      chart_parts =
        prs.template_parts
        |> Map.keys()
        |> Enum.filter(&String.starts_with?(&1, "ppt/charts/"))

      assert chart_parts == []
    end

    test "strips embedding parts from template parts" do
      prs = Podium.new(template: @default_template_path)

      embedding_parts =
        prs.template_parts
        |> Map.keys()
        |> Enum.filter(&String.starts_with?(&1, "ppt/embeddings/"))

      assert embedding_parts == []
    end

    test "preserves non-slide parts (themes, masters, layouts)" do
      prs = Podium.new(template: @default_template_path)

      assert Map.has_key?(prs.template_parts, "ppt/slideMasters/slideMaster1.xml")
      assert Map.has_key?(prs.template_parts, "ppt/theme/theme1.xml")
      assert Map.has_key?(prs.template_parts, "[Content_Types].xml")
      assert Map.has_key?(prs.template_parts, "_rels/.rels")
    end

    test "strips slide overrides from content types" do
      prs = Podium.new(template: @default_template_path)

      slide_overrides =
        prs.content_types.overrides
        |> Map.keys()
        |> Enum.filter(&String.match?(&1, ~r{/ppt/slides/slide\d+\.xml$}))

      assert slide_overrides == []
    end

    test "strips chart overrides from content types" do
      prs = Podium.new(template: @default_template_path)

      chart_overrides =
        prs.content_types.overrides
        |> Map.keys()
        |> Enum.filter(&String.match?(&1, ~r{/ppt/charts/chart\d+\.xml$}))

      assert chart_overrides == []
    end

    test "preserves non-slide content type overrides" do
      prs = Podium.new(template: @default_template_path)

      assert Map.has_key?(prs.content_types.overrides, "/ppt/presentation.xml")
      assert Map.has_key?(prs.content_types.overrides, "/ppt/slideMasters/slideMaster1.xml")
    end

    test "strips slide relationships from pres rels" do
      prs = Podium.new(template: @default_template_path)

      slide_rels =
        Enum.filter(prs.pres_rels.rels, fn
          {_id, type, target} ->
            type == Constants.rt(:slide) and String.match?(target, ~r{slides/slide\d+\.xml$})

          {_id, _type, _target, _ext} ->
            false
        end)

      assert slide_rels == []
    end

    test "preserves non-slide pres rels (master, theme, etc)" do
      prs = Podium.new(template: @default_template_path)

      types = Enum.map(prs.pres_rels.rels, fn
        {_id, type, _target} -> type
        {_id, type, _target, _ext} -> type
      end)

      assert Constants.rt(:slide_master) in types
      assert Constants.rt(:theme) in types
    end
  end

  describe "saving with custom template" do
    test "saves a presentation with no slides" do
      prs = Podium.new(template: @default_template_path)

      {:ok, binary} = Podium.save_to_memory(prs)
      parts = PptxHelpers.unzip_pptx_binary(binary)

      assert Map.has_key?(parts, "ppt/presentation.xml")
      assert Map.has_key?(parts, "[Content_Types].xml")
      assert Map.has_key?(parts, "ppt/slideMasters/slideMaster1.xml")
    end

    test "saves a presentation with one blank slide" do
      prs =
        Podium.new(template: @default_template_path)
        |> Podium.add_slide(Podium.Slide.new(:blank))

      {:ok, binary} = Podium.save_to_memory(prs)
      parts = PptxHelpers.unzip_pptx_binary(binary)

      assert Map.has_key?(parts, "ppt/slides/slide1.xml")
      assert Map.has_key?(parts, "ppt/slides/_rels/slide1.xml.rels")
    end

    test "saves a presentation with multiple slides" do
      prs =
        Podium.new(template: @default_template_path)
        |> Podium.add_slide(Podium.Slide.new(:blank))
        |> Podium.add_slide(Podium.Slide.new(:blank))
        |> Podium.add_slide(Podium.Slide.new(:blank))

      {:ok, binary} = Podium.save_to_memory(prs)
      parts = PptxHelpers.unzip_pptx_binary(binary)

      assert Map.has_key?(parts, "ppt/slides/slide1.xml")
      assert Map.has_key?(parts, "ppt/slides/slide2.xml")
      assert Map.has_key?(parts, "ppt/slides/slide3.xml")
    end

    test "presentation XML uses custom template structure" do
      prs =
        Podium.new(template: @default_template_path)
        |> Podium.add_slide(Podium.Slide.new(:blank))

      {:ok, binary} = Podium.save_to_memory(prs)
      parts = PptxHelpers.unzip_pptx_binary(binary)

      pres_xml = parts["ppt/presentation.xml"]

      # Should have slide references
      assert pres_xml =~ "<p:sldIdLst>"
      assert pres_xml =~ "<p:sldId"

      # Should preserve slide dimensions
      assert pres_xml =~ ~s(cx=)
      assert pres_xml =~ ~s(cy=)
    end

    test "content types XML includes new slides" do
      prs =
        Podium.new(template: @default_template_path)
        |> Podium.add_slide(Podium.Slide.new(:blank))

      {:ok, binary} = Podium.save_to_memory(prs)
      parts = PptxHelpers.unzip_pptx_binary(binary)

      ct_xml = parts["[Content_Types].xml"]
      assert ct_xml =~ "/ppt/slides/slide1.xml"
    end

    test "pres rels XML includes new slide relationships" do
      prs =
        Podium.new(template: @default_template_path)
        |> Podium.add_slide(Podium.Slide.new(:blank))

      {:ok, binary} = Podium.save_to_memory(prs)
      parts = PptxHelpers.unzip_pptx_binary(binary)

      pres_rels = parts["ppt/_rels/presentation.xml.rels"]
      assert pres_rels =~ "slides/slide1.xml"
    end

    test "slide rels reference correct layout" do
      prs =
        Podium.new(template: @default_template_path)
        |> Podium.add_slide(Podium.Slide.new(3))

      {:ok, binary} = Podium.save_to_memory(prs)
      parts = PptxHelpers.unzip_pptx_binary(binary)

      slide_rels = parts["ppt/slides/_rels/slide1.xml.rels"]
      assert slide_rels =~ "slideLayout3.xml"
    end
  end

  describe "custom template with charts" do
    test "adds chart to slide from custom template" do
      chart_data =
        Podium.Chart.ChartData.new()
        |> Podium.Chart.ChartData.add_categories(["Q1", "Q2", "Q3"])
        |> Podium.Chart.ChartData.add_series("Revenue", [100, 200, 300])

      slide =
        Podium.Slide.new(:blank)
        |> Podium.Slide.add_chart(:column_clustered, chart_data,
          x: 304_800,
          y: 1_219_200,
          width: 8_229_600,
          height: 4_419_600
        )

      prs =
        Podium.new(template: @default_template_path)
        |> Podium.add_slide(slide)

      {:ok, binary} = Podium.save_to_memory(prs)
      parts = PptxHelpers.unzip_pptx_binary(binary)

      # Chart XML should be present
      assert Map.has_key?(parts, "ppt/charts/chart1.xml")
      assert Map.has_key?(parts, "ppt/charts/_rels/chart1.xml.rels")

      # Embedded Excel should be present
      assert Map.has_key?(parts, "ppt/embeddings/Microsoft_Excel_Sheet1.xlsx")

      # Slide XML should reference the chart
      slide_xml = parts["ppt/slides/slide1.xml"]
      assert slide_xml =~ "<p:graphicFrame"

      # Content types should include chart
      ct_xml = parts["[Content_Types].xml"]
      assert ct_xml =~ "/ppt/charts/chart1.xml"
    end

    test "adds multiple charts across slides" do
      chart_data =
        Podium.Chart.ChartData.new()
        |> Podium.Chart.ChartData.add_categories(["A", "B"])
        |> Podium.Chart.ChartData.add_series("S1", [1, 2])

      slide1 =
        Podium.Slide.new(:blank)
        |> Podium.Slide.add_chart(:column_clustered, chart_data,
          x: 0,
          y: 0,
          width: 5_000_000,
          height: 3_000_000
        )

      slide2 =
        Podium.Slide.new(:blank)
        |> Podium.Slide.add_chart(:pie, chart_data,
          x: 0,
          y: 0,
          width: 5_000_000,
          height: 3_000_000
        )

      prs =
        Podium.new(template: @default_template_path)
        |> Podium.add_slide(slide1)
        |> Podium.add_slide(slide2)

      {:ok, binary} = Podium.save_to_memory(prs)
      parts = PptxHelpers.unzip_pptx_binary(binary)

      assert Map.has_key?(parts, "ppt/charts/chart1.xml")
      assert Map.has_key?(parts, "ppt/charts/chart2.xml")
    end
  end

  describe "custom template with text boxes" do
    test "adds text box to custom template slide" do
      slide =
        Podium.Slide.new(:blank)
        |> Podium.Slide.add_text_box("Hello from custom template",
          x: 304_800,
          y: 248_594,
          width: 8_229_600,
          height: 475_306
        )

      prs =
        Podium.new(template: @default_template_path)
        |> Podium.add_slide(slide)

      {:ok, binary} = Podium.save_to_memory(prs)
      parts = PptxHelpers.unzip_pptx_binary(binary)

      slide_xml = parts["ppt/slides/slide1.xml"]
      assert slide_xml =~ "Hello from custom template"
    end
  end

  describe "custom template with high layout indices" do
    test "uses integer layout index beyond 11" do
      slide = Podium.Slide.new(25)

      prs =
        Podium.new(template: @default_template_path)
        |> Podium.add_slide(slide)

      {:ok, binary} = Podium.save_to_memory(prs)
      parts = PptxHelpers.unzip_pptx_binary(binary)

      slide_rels = parts["ppt/slides/_rels/slide1.xml.rels"]
      assert slide_rels =~ "slideLayout25.xml"
    end
  end

  describe "custom template dimension handling" do
    test "no layout scaling when slide width matches template" do
      # Template is 4:3 (9,144,000), use same width
      prs =
        Podium.new(template: @default_template_path)
        |> Podium.add_slide(Podium.Slide.new(:blank))

      {:ok, binary} = Podium.save_to_memory(prs)
      parts = PptxHelpers.unzip_pptx_binary(binary)

      # Just verify it saves without error
      assert Map.has_key?(parts, "ppt/slides/slide1.xml")
    end

    test "dimensions appear in output presentation XML" do
      prs =
        Podium.new(template: @default_template_path)
        |> Podium.add_slide(Podium.Slide.new(:blank))

      {:ok, binary} = Podium.save_to_memory(prs)
      parts = PptxHelpers.unzip_pptx_binary(binary)

      pres_xml = parts["ppt/presentation.xml"]
      assert pres_xml =~ ~s(cx="9144000")
      assert pres_xml =~ ~s(cy="6858000")
    end

    test "overridden dimensions appear in output presentation XML" do
      prs =
        Podium.new(
          template: @default_template_path,
          slide_width: 12_192_000,
          slide_height: 6_858_000
        )
        |> Podium.add_slide(Podium.Slide.new(:blank))

      {:ok, binary} = Podium.save_to_memory(prs)
      parts = PptxHelpers.unzip_pptx_binary(binary)

      pres_xml = parts["ppt/presentation.xml"]
      assert pres_xml =~ ~s(cx="12192000")
      assert pres_xml =~ ~s(cy="6858000")
    end
  end

  describe "custom template preserves XML structure" do
    test "preserves sldMasterIdLst from template" do
      prs =
        Podium.new(template: @default_template_path)
        |> Podium.add_slide(Podium.Slide.new(:blank))

      {:ok, binary} = Podium.save_to_memory(prs)
      parts = PptxHelpers.unzip_pptx_binary(binary)

      pres_xml = parts["ppt/presentation.xml"]
      assert pres_xml =~ "<p:sldMasterIdLst>"
      assert pres_xml =~ "</p:sldMasterIdLst>"
    end

    test "sldIdLst is inserted after sldMasterIdLst" do
      prs =
        Podium.new(template: @default_template_path)
        |> Podium.add_slide(Podium.Slide.new(:blank))

      {:ok, binary} = Podium.save_to_memory(prs)
      parts = PptxHelpers.unzip_pptx_binary(binary)

      pres_xml = parts["ppt/presentation.xml"]

      master_end = :binary.match(pres_xml, "</p:sldMasterIdLst>")
      slide_start = :binary.match(pres_xml, "<p:sldIdLst>")

      assert master_end != :nomatch
      assert slide_start != :nomatch

      {master_pos, _} = master_end
      {slide_pos, _} = slide_start

      # sldIdLst should come after sldMasterIdLst
      assert slide_pos > master_pos
    end

    test "preserves namespace declarations" do
      prs =
        Podium.new(template: @default_template_path)
        |> Podium.add_slide(Podium.Slide.new(:blank))

      {:ok, binary} = Podium.save_to_memory(prs)
      parts = PptxHelpers.unzip_pptx_binary(binary)

      pres_xml = parts["ppt/presentation.xml"]
      assert pres_xml =~ "xmlns:p="
      assert pres_xml =~ "xmlns:a="
      assert pres_xml =~ "xmlns:r="
    end
  end

  describe "save to file with custom template" do
    test "writes to disk and reads back" do
      prs =
        Podium.new(template: @default_template_path)
        |> Podium.add_slide(Podium.Slide.new(:blank))

      tmp_path = Path.join(System.tmp_dir!(), "podium_custom_template_test.pptx")
      on_exit(fn -> File.rm(tmp_path) end)

      assert :ok = Podium.save(prs, tmp_path)

      # Read it back
      parts = PptxHelpers.unzip_pptx(tmp_path)
      assert Map.has_key?(parts, "ppt/slides/slide1.xml")
      assert Map.has_key?(parts, "ppt/presentation.xml")
    end
  end

  describe "core properties with custom template" do
    test "sets core properties on custom template presentation" do
      prs =
        Podium.new(template: @default_template_path, title: "Custom Template Pres", author: "Test")
        |> Podium.add_slide(Podium.Slide.new(:blank))

      {:ok, binary} = Podium.save_to_memory(prs)
      parts = PptxHelpers.unzip_pptx_binary(binary)

      core_xml = parts["docProps/core.xml"]
      assert core_xml =~ "Custom Template Pres"
      assert core_xml =~ "Test"
    end
  end

  describe "notes with custom template" do
    test "adds speaker notes to slide from custom template" do
      slide =
        Podium.Slide.new(:blank, notes: "These are my notes")

      prs =
        Podium.new(template: @default_template_path)
        |> Podium.add_slide(slide)

      {:ok, binary} = Podium.save_to_memory(prs)
      parts = PptxHelpers.unzip_pptx_binary(binary)

      assert Map.has_key?(parts, "ppt/notesSlides/notesSlide1.xml")
      notes_xml = parts["ppt/notesSlides/notesSlide1.xml"]
      assert notes_xml =~ "These are my notes"
    end
  end
end
