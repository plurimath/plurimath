# frozen_string_literal: true

Plurimath.load_mml

module Plurimath
  class Mathml
    class Translator
      include Mathml::FormulaTransformation

      # Element name (the class name inside the version module) → the
      # translator method for it, or :skip for elements that contribute
      # nothing to the Plurimath model. Mml::V2, Mml::V3 and Mml::V4 carry
      # the same element names, so a model from any version — the tree this
      # translator's parser builds, or a host's own MathML model —
      # translates through the same table.
      TRANSLATIONS = {
        "Math" => :math_to_formula,
        "Mrow" => :mrow_to_mrow,
        "Mover" => :mover_to_overset,
        "Munder" => :munder_to_underset,
        "Munderover" => :munderover_to_underover,
        "Msup" => :msup_to_power,
        "Msub" => :msub_to_base,
        "Msubsup" => :msubsup_to_powerbase,
        "Mfrac" => :mfrac_to_frac,
        "Mfraction" => :mfrac_to_frac,
        "Msqrt" => :msqrt_to_sqrt,
        "Mroot" => :mroot_to_root,
        "Mi" => :mi_to_symbol,
        "Mo" => :mo_to_symbol,
        "Mn" => :mn_to_number,
        "Mtext" => :mtext_to_text,
        "Mstyle" => :mstyle_to_mstyle,
        "Mtable" => :mtable_to_table,
        "Mtr" => :mtr_to_tr,
        "Mtd" => :mtd_to_td,
        "Mfenced" => :mfenced_to_fenced,
        "Mphantom" => :mphantom_to_phantom,
        "Menclose" => :menclose_to_menclose,
        "Merror" => :merror_to_merror,
        "Mlongdiv" => :mlongdiv_to_longdiv,
        "Mstack" => :mstack_to_stackrel,
        "Msrow" => :msrow_to_formula,
        "Msgroup" => :msgroup_to_msgroup,
        "Msline" => :msline_to_msline,
        "Mpadded" => :mpadded_to_mpadded,
        "Mglyph" => :mglyph_to_mglyph,
        "Mmultiscripts" => :mmultiscripts_to_multiscript,
        "Mlabeledtr" => :mlabeledtr_to_mlabeledtr,
        "Semantics" => :semantics_to_semantics,
        "Maction" => :maction_to_selected_child,
        "None" => :none_to_none,
        "Ms" => :ms_to_ms,
        "Mscarries" => :mscarries_to_scarries,
        "Mscarry" => :mscarry_to_mscarry,
        "Annotation" => :skip,
        "AnnotationXml" => :skip,
        "Malignmark" => :skip,
        "Maligngroup" => :skip,
        "Mspace" => :mspace_to_space,
        "Mprescripts" => :mprescripts_to_prescripts,
      }.freeze

      def initialize(annotations: nil)
        @memoized = {}
        @annotation_groups = annotations || []
      end

      # Main entry point: Mml model → Plurimath model.
      #
      # MathML 4 allows `intent` and `arg` on any element (plurimath#853):
      # any translated node whose source element carries them is wrapped in
      # Function::Intent / Function::Arg, so the annotation survives a read
      # and is written back. An mrow whose intent is a measurement-uncertainty
      # marker is read into Function::Uncertainty instead, which owns that
      # intent. `annotate_arg: false` translates one element without its own
      # arg (the uncertainty reader takes the `arg="unit"` child's content,
      # not the marker's argument annotation).
      def mml_to_plurimath(mml_node, annotate_arg: true)
        return nil if mml_node.nil?
        return text_node_to_plurimath(mml_node) if mml_node.is_a?(String)

        translation = translation_for(mml_node)
        raise "Unknown mml node type: #{mml_node.class}" unless translation
        return if translation == :skip

        result = send(translation, mml_node)
        return nil if result.nil?
        return annotate_math_root(result, mml_node, annotate_arg) if math_root?(mml_node)

        result = wrap_arg(result, mml_node) if annotate_arg
        wrap_intent(result, mml_node)
      end

      private

      def wrap_arg(result, mml_node)
        arg = attribute_of(mml_node, :arg)
        return result unless present_attr?(arg)

        Plurimath::Math::Function::Arg.new(
          result,
          Plurimath::Math::Symbols::Symbol.new(arg),
        )
      end

      def wrap_intent(result, mml_node)
        intent = attribute_of(mml_node, :intent)
        return result unless present_attr?(intent)
        return result if result.is_a?(Plurimath::Math::Function::Uncertainty)
        return result if result.is_a?(Plurimath::Math::Function::Intent)

        Plurimath::Math::Function::Intent.new(
          result,
          Plurimath::Math::Function::Text.new(intent),
        )
      end

      # <math> keeps its Formula root: its own annotations wrap the content
      # inside it. A single-child formula is unwrapped first so a read, write,
      # re-read cycle gives the same node tree.
      def annotate_math_root(formula, mml_node, annotate_arg)
        content = formula.value.length == 1 ? formula.value.first : formula
        annotated = content
        if annotate_arg
          arg = attribute_of(mml_node, :arg)
          if present_attr?(arg)
            annotated = Plurimath::Math::Function::Arg.new(
              annotated,
              Plurimath::Math::Symbols::Symbol.new(arg),
            )
          end
        end
        intent = attribute_of(mml_node, :intent)
        if present_attr?(intent)
          annotated = Plurimath::Math::Function::Intent.new(
            annotated,
            Plurimath::Math::Function::Text.new(intent),
          )
        end
        return formula if annotated.equal?(content)

        Plurimath::Math::Formula.new(
          [annotated],
          display_style: formula.displaystyle,
        )
      end

      def attribute_of(mml_node, name)
        mml_node.public_send(name) if mml_node.respond_to?(name)
      end

      def math_root?(mml_node)
        mml_node.is_a?(Mml::Base::Math)
      end

      # The translator for a node: the nearest ancestor (the node's own
      # class first, so a substituted subclass still translates as its
      # element) whose element name the table knows.
      def translation_for(mml_node)
        mml_node.class.ancestors.each do |klass|
          translation = TRANSLATIONS[klass.name&.split("::")&.last]
          return translation if translation
        end
        nil
      end

      # MathML element: <math>
      def math_to_formula(math)
        children = ordered_children(math)
        formula_values = children.filter_map do |child|
          mml_to_plurimath(child)
        end
        formula_values = nary_check(formula_values)
        display_style = boolean_to_displaystyle(math.display)
        # plurimath#477 output carries displaystyle on <math> itself.
        if math.respond_to?(:displaystyle) && present_attr?(math.displaystyle)
          display_style = boolean_to_displaystyle(math.displaystyle)
        end

        if formula_values.length == 1 && formula_values.first.respond_to?(:is_mstyle?) && formula_values.first.is_mstyle?
          mstyle = formula_values.first
          formula_values = Array(mstyle.value)
          display_style = mstyle.displaystyle
        end

        Plurimath::Math::Formula.new(
          formula_values,
          display_style: display_style,
        )
      end

      # MathML element: <mrow>
      def mrow_to_mrow(mrow)
        return mrow_to_uncertainty(mrow) if uncertainty_mrow?(mrow)
        # An mrow carrying mathcolor/mathvariant is what plurimath#477 emits
        # in place of <mstyle>; read it back the same way.
        return mstyle_to_mstyle(mrow) if styled_mrow?(mrow)

        children = ordered_children(mrow)
        formula_values = children.filter_map do |child|
          mml_to_plurimath(child)
        end
        return nil if formula_values.empty?

        combined = nary_check(combine_function_with_parens(formula_values))
        mrow_obj = Plurimath::Math::Formula::Mrow.new(combined)
        mrow_obj.send(:organize_value)
        preserve_explicit_nary_body!(mrow_obj.value)
        fill_ternary_third_values(mrow_obj.value)
        return mrow_obj.value.first if mrow_obj.value.length == 1

        if mrow.respond_to?(:intent) && present_attr?(mrow.intent)
          return Plurimath::Math::Function::Intent.new(
            mrow_obj,
            Plurimath::Math::Function::Text.new(mrow.intent),
          )
        end

        Plurimath::Math::Formula.new(mrow_obj.value)
      end

      # An mrow whose intent is an uncertainty marker (plurimath#493). The
      # marker is authoritative; the visible children are regenerated on
      # output, so only the child marked arg="unit" is read.
      def uncertainty_mrow?(mrow)
        mrow.respond_to?(:intent) && UncertaintyMarker.marker?(mrow.intent)
      end

      def mrow_to_uncertainty(mrow)
        UncertaintyMarker.build(mrow.intent) { uncertainty_unit(mrow) }
      end

      def uncertainty_unit(mrow)
        units = ordered_children(mrow).select do |child|
          child.respond_to?(:arg) && child.arg == "unit"
        end
        return if units.empty?

        if units.length > 1
          raise Plurimath::Errors::InvalidUncertainty.new(
            "intent #{mrow.intent.inspect}: more than one arg=\"unit\" child",
          )
        end

        unit = mml_to_plurimath(units.first, annotate_arg: false)
        return if unit.nil?

        unit.is_a?(Plurimath::Math::Formula) ? unit : Plurimath::Math::Formula.new([unit])
      end

      # MathML element: <mover> base overscript
      # Note: Overset convention is parameter_one=overscript, parameter_two=base
      # (reversed from MathML document order) to match rendering methods
      def mover_to_overset(mover)
        children = content_children(mover)
        base = filter_child(mml_to_plurimath(children[0]))
        overscript = filter_child(mml_to_plurimath(children[1]))
        # An accent character that has no function mapping arrives as a plain
        # symbol; promote it here, where it is unambiguously an accent.
        if overscript.instance_of?(Plurimath::Math::Symbols::Symbol)
          overscript =
            Utility.contextual_accent_from_token(overscript.value) || overscript
        end
        options = {}
        options[:accent] = true if truthy_mathml_bool?(mover.accent)

        case overscript&.class_name
        when "obrace", "ubrace"
          overscript.parameter_one = base
          overscript
        when "hat", "ddot", "vec", "tilde"
          overscript.parameter_one = base
          overscript.attributes = options if overscript.respond_to?(:attributes=)
          overscript
        when "period", "dot"
          new_element = overscript.is_a?(Plurimath::Math::Symbols::Period) ? Plurimath::Math::Function::Dot.new : overscript
          new_element.parameter_one = base
          new_element.attributes = options if new_element.respond_to?(:attributes=)
          new_element
        when "bar"
          overscript.parameter_one = base
          overscript
        when "ul", "underline"
          Plurimath::Math::Function::Bar.new(base, options)
        else
          Plurimath::Math::Function::Overset.new(overscript, base, options)
        end
      end

      # MathML element: <munder> base underscript
      def munder_to_underset(munder)
        children = content_children(munder)
        base = mml_to_plurimath(children[0])
        underscript = mml_to_plurimath(children[1])
        options = {}
        options[:accentunder] = true if truthy_mathml_bool?(munder.accentunder)

        if base.is_a?(Plurimath::Math::Function::Vec) ||
            (base.respond_to?(:is_ternary_function?) && base.is_ternary_function? && !base.any_value_exist?)
          base.parameter_one = underscript
          base.attributes = options if base.respond_to?(:attributes=)
          return base
        end

        if base.respond_to?(:is_binary_function?) && base.is_binary_function? && !base.any_value_exist?
          base.parameter_one = underscript
          return base
        end

        case underscript&.class_name
        when "obrace", "ubrace", "ul", "underline"
          underscript.parameter_one = base
          underscript
        when "bar"
          Plurimath::Math::Function::Ul.new(base, options)
        else
          Plurimath::Math::Function::Underset.new(underscript, base, options)
        end
      end

      # MathML element: <munderover> base underscript overscript
      def munderover_to_underover(munderover)
        children = content_children(munderover)
        base = filter_child(mml_to_plurimath(children[0]))
        underscript = filter_child(mml_to_plurimath(children[1]))
        overscript = filter_child(mml_to_plurimath(children[2]))

        if base&.is_ternary_function? && !base.any_value_exist?
          base.parameter_one = underscript
          base.parameter_two = overscript
          base
        elsif base&.is_nary_symbol?
          Plurimath::Math::Function::Nary.new(
            base,
            underscript,
            overscript,
            nil,
            { type: "undOvr" },
          )
        else
          Plurimath::Math::Function::Underover.new(base, underscript,
                                                   overscript)
        end
      end

      # MathML element: <msup> base superscript
      def msup_to_power(sup)
        children = content_children(sup)
        base = filter_child(mml_to_plurimath(children[0]))
        superscript = filter_child(mml_to_plurimath(children[1]))
        if base&.is_binary_function? && !base.any_value_exist?
          base.parameter_one = superscript
          return base
        end

        Plurimath::Math::Function::Power.new(base, superscript)
      end

      # MathML element: <msub> base subscript
      def msub_to_base(sub)
        children = content_children(sub)
        base = filter_child(mml_to_plurimath(children[0]))
        subscript = filter_child(mml_to_plurimath(children[1]))
        if base&.is_binary_function? && !base.any_value_exist?
          base.parameter_one = subscript
          return base
        end

        Plurimath::Math::Function::Base.new(base, subscript)
      end

      # MathML element: <msubsup> base subscript superscript
      def msubsup_to_powerbase(subsup)
        children = content_children(subsup)
        base = filter_child(mml_to_plurimath(children[0]))
        subscript = filter_child(mml_to_plurimath(children[1]))
        superscript = filter_child(mml_to_plurimath(children[2]))

        if base&.is_ternary_function? && !base.any_value_exist?
          base.parameter_one = subscript
          base.parameter_two = superscript
          return base
        elsif base&.is_binary_function? && !base.any_value_exist?
          base.parameter_one = subscript
          base.parameter_two = superscript
          return base
        end

        Plurimath::Math::Function::PowerBase.new(base, subscript, superscript)
      end

      # MathML element: <mi> - identifier
      def mi_to_symbol(mi)
        value = mixed_text(mi)
        return nil if value.nil? || (value.respond_to?(:empty?) && value.empty?)

        apply_font_style(mi, mathml_symbol(value))
      end

      # MathML element: <mo> - operator
      def mo_to_symbol(mo)
        value = mixed_text(mo)
        # Handle linebreak="newline" attribute - creates a Linebreak wrapper
        if mo.linebreak == "newline"
          attributes = {}
          attributes[:linebreakstyle] = mo.linebreakstyle if mo.linebreakstyle
          symbol =
            if value.nil? || value == ""
              Plurimath::Math::Symbols::Symbol.new(nil)
            else
              mathml_symbol(value)
            end
          symbol = Plurimath::Math::Symbols::Symbol.new(value) if symbol.nil? || symbol.is_a?(Array)
          return Plurimath::Math::Function::Linebreak.new(
            symbol,
            attributes,
          )
        end

        if value.nil? || value == ""
          result = Plurimath::Math::Symbols::Symbol.new(nil)
          options = {}
          options[:rspace] = mo.rspace if mo.respond_to?(:rspace) && mo.rspace
          result.options = options if options.any?
          return result
        end

        result = mathml_symbol(value)
        result = Plurimath::Math::Symbols::Symbol.new(value) if result.nil? || result.is_a?(Array)
        if result.instance_of?(Plurimath::Math::Symbols::Symbol)
          options = {}
          options[:rspace] = mo.rspace if mo.respond_to?(:rspace) && mo.rspace
          result.options = options if options.any?
        end
        apply_font_style(mo, result)
      end

      # MathML element: <mn> - number
      def mn_to_number(mn)
        value = mixed_text(mn) || ""
        apply_font_style(mn, Plurimath::Math::Number.new(value))
      end

      # MathML element: <mtext> - text
      def mtext_to_text(mtext)
        text_obj = Plurimath::Math::Function::Text.new
        text_obj.value = mixed_text(mtext)
        apply_font_style(mtext, text_obj)
      end

      # MathML element: <none>
      def none_to_none(_node)
        nil
      end

      # MathML element: <ms> - string
      def ms_to_ms(ms)
        children = ordered_children(ms)
        text_content = children.filter_map do |child|
          extract_ms_text(child)
        end.join(" ")
        options = node_options(ms, %i[lquote rquote])
        apply_font_style(
          ms,
          Plurimath::Math::Function::Ms.new(text_content.empty? ? nil : text_content, options),
        )
      end

      # MathML element: <mfrac> numerator denominator
      def mfrac_to_frac(frac)
        children = content_children(frac)
        numerator = mml_to_plurimath(children[0])
        denominator = mml_to_plurimath(children[1])
        options = {}
        options[:linethickness] = frac.linethickness if frac.linethickness
        options[:bevelled] = frac.bevelled if frac.bevelled
        Plurimath::Math::Function::Frac.new(numerator, denominator, options)
      end

      # MathML element: <msqrt> - square root
      def msqrt_to_sqrt(sqrt)
        children = content_children(sqrt)
        radicand = children.filter_map { |child| mml_to_plurimath(child) }
        Plurimath::Math::Function::Sqrt.new(wrap_children(radicand))
      end

      # MathML element: <mroot> radicand index
      def mroot_to_root(root)
        children = content_children(root)
        radicand = filter_child(mml_to_plurimath(children[0]))
        index = filter_child(mml_to_plurimath(children[1]))
        Plurimath::Math::Function::Root.new(index, radicand)
      end

      # MathML element: <mphantom> - phantom
      def mphantom_to_phantom(phantom)
        children = ordered_children(phantom)
        content = children.filter_map { |child| mml_to_plurimath(child) }
        content_obj = wrap_children(content)
        content_obj = normalize_phantom_child(content_obj)
        Plurimath::Math::Function::Phantom.new(content_obj)
      end

      # MathML element: <menclose> - enclose
      def menclose_to_menclose(enclose)
        children = ordered_children(enclose)
        content = children.filter_map { |child| mml_to_plurimath(child) }
        notation = enclose.notation
        content_obj = content.size == 1 ? content.first : Plurimath::Math::Formula.new(content)
        Plurimath::Math::Function::Menclose.new(notation, content_obj)
      end

      # MathML element: <merror> - error
      def merror_to_merror(error)
        children = ordered_children(error)
        content = children.filter_map { |child| mml_to_plurimath(child) }
        Plurimath::Math::Function::Merror.new(wrap_children(content))
      end

      def styled_mrow?(mrow)
        present_attr?(mrow.respond_to?(:mathcolor) && mrow.mathcolor) ||
          present_attr?(mathvariant_of(mrow))
      end

      # Mml::V4::Mrow has no mathvariant attribute of its own; MathML 4
      # makes it global, and mml keeps it in other_attributes.
      def mathvariant_of(node)
        return node.mathvariant if node.respond_to?(:mathvariant)
        return unless node.respond_to?(:other_attributes)

        node.other_attributes&.fetch("mathvariant", nil)
      end

      def present_attr?(value)
        !value.nil? && !value.to_s.empty?
      end

      # Reads the named attributes the element model carries into an options
      # hash, keeping an authored empty value and omitting an absent one.
      def node_options(node, keys)
        keys.each_with_object({}) do |key, options|
          next unless node.respond_to?(key)

          value = node.public_send(key)
          options[key] = value unless value.nil?
        end
      end

      # MathML element: <mstyle> - style
      def mstyle_to_mstyle(style)
        children = ordered_children(style)
        content = children.filter_map { |child| mml_to_plurimath(child) }
        content_obj = wrap_children(content)

        has_color = style.respond_to?(:mathcolor) && style.mathcolor && !style.mathcolor.empty?
        background = style.respond_to?(:mathbackground) ? style.mathbackground : nil
        has_background = background && !background.empty?
        variant = mathvariant_of(style)
        has_variant = present_attr?(variant)

        if has_color
          content_obj = Plurimath::Math::Function::Color.new(
            Plurimath::Math::Function::Text.new(style.mathcolor),
            content_obj,
          )
        end

        if has_background
          content_obj = Plurimath::Math::Function::Color.new(
            Plurimath::Math::Function::Text.new(background),
            content_obj,
            { backgroundcolor: true },
          )
        end

        if has_variant
          font_class = Plurimath::Utility::FONT_STYLES[variant.to_sym]
          return font_class.new(content_obj, variant) if font_class
        end

        return content_obj if has_color || has_background

        fill_ternary_third_values(content)
        Plurimath::Math::Formula::Mstyle.new(
          content,
          display_style: boolean_to_displaystyle(style.displaystyle),
        )
      end

      # MathML element: <mfenced> - fenced
      def mfenced_to_fenced(fenced)
        children = ordered_children(fenced)
        content = children.filter_map do |child|
          mml_to_plurimath(child)
        end.map { |child| filter_child(child) }
        open_value = fenced.open || default_fenced_open(fenced)
        close_value = fenced.close || default_fenced_close(fenced)

        Plurimath::Math::Function::Fenced.new(
          resolve_paren(open_value),
          content,
          resolve_paren(close_value),
          { separators: fenced.separators || "," },
        )
      end

      # MathML element: <mtable> - table
      def mtable_to_table(table)
        table_content = ordered_children(table).filter_map do |row|
          mml_to_plurimath(row)
        end
        table_obj = Plurimath::Math::Function::Table.new(table_content)
        # Set table attributes
        table_obj.frame = table.frame if table.respond_to?(:frame) && table.frame
        table_obj.rowlines = table.rowlines if table.respond_to?(:rowlines) && table.rowlines
        table_obj.columnlines = table.columnlines if table.respond_to?(:columnlines) && table.columnlines
        table_obj
      end

      # MathML element: <mtr> - table row
      def mtr_to_tr(tr)
        cells = ordered_children(tr).map { |cell| mml_to_plurimath(cell) }
        Plurimath::Math::Function::Tr.new(cells)
      end

      # MathML element: <mtd> - table cell
      def mtd_to_td(td)
        children = ordered_children(td)
        content = children.filter_map { |child| mml_to_plurimath(child) }
        Plurimath::Math::Function::Td.new(content)
      end

      # MathML element: <mlongdiv> - long division
      def mlongdiv_to_longdiv(longdiv)
        children = ordered_children(longdiv)
        content = children.filter_map { |child| mml_to_plurimath(child) }
        Plurimath::Math::Function::Longdiv.new(content)
      end

      # MathML element: <mstack> - stacked
      def mstack_to_stackrel(stack)
        children = ordered_children(stack)
        content = children.filter_map { |child| mml_to_plurimath(child) }
        Plurimath::Math::Function::Stackrel.new(wrap_children(content))
      end

      # MathML element: <msrow> - stack row
      def msrow_to_formula(msrow)
        children = ordered_children(msrow)
        content = children.filter_map { |child| mml_to_plurimath(child) }
        return nil if content.empty?

        options = node_options(msrow, %i[position])
        Plurimath::Math::Formula.new(content, options: options)
      end

      # MathML element: <msgroup> - group
      def msgroup_to_msgroup(sgroup)
        content = ordered_children(sgroup).filter_map do |child|
          if child.is_a?(String)
            Plurimath::Math::Function::Text.new(child)
          else
            mml_to_plurimath(child)
          end
        end
        options = node_options(sgroup, %i[position shift])
        Plurimath::Math::Function::Msgroup.new(content, options)
      end

      # MathML element: <msline> - line
      def msline_to_msline(sline)
        children = ordered_children(sline)
        content = children.filter_map { |child| mml_to_plurimath(child) }
        options = node_options(sline, %i[position length])
        Plurimath::Math::Function::Msline.new(wrap_children(content), options)
      end

      # MathML element: <mpadded> - padded
      def mpadded_to_mpadded(padded)
        children = ordered_children(padded)
        content = children.filter_map { |child| mml_to_plurimath(child) }
        options = {}
        options[:height] = padded.height if padded.height
        options[:depth] = padded.depth if padded.depth
        options[:width] = padded.width if padded.width
        options[:lspace] = padded.lspace if padded.lspace
        options[:rspace] = padded.rspace if padded.rspace
        options[:voffset] = padded.voffset if padded.voffset
        Plurimath::Math::Function::Mpadded.new(wrap_children(content), options)
      end

      # MathML element: <mglyph> - glyph
      def mglyph_to_mglyph(glyph)
        src = glyph.src
        alt = glyph.alt
        index = glyph.index
        Plurimath::Math::Function::Mglyph.new(src: src, alt: alt, index: index)
      end

      # MathML element: <mmultiscripts> - multiscripts
      def mmultiscripts_to_multiscript(multiscripts)
        children = ordered_children(multiscripts)
        return Plurimath::Math::Function::Multiscript.new if children.empty?

        base = convert_multiscript_child(children[0])
        has_prescripts = !multiscripts.mprescripts_value.nil?
        element_order = multiscripts.element_order
        mpre_index = element_order.index { |el| el.name == "mprescripts" }

        if has_prescripts && mpre_index
          post_element_count = multiscript_post_element_count(element_order,
                                                              mpre_index)
          post_children, pre_children = split_multiscript_children(children,
                                                                   post_element_count)

          post_subs, post_sups = split_script_pairs(post_children)
          pre_subs, pre_sups = split_script_pairs(pre_children, compact: true)
          base_with_posts = attach_postscripts(base, post_subs, post_sups)
          Plurimath::Math::Function::Multiscript.new(base_with_posts, pre_subs,
                                                     pre_sups)
        else
          remaining = convert_multiscript_children(children[1..])
          subscripts, superscripts = split_script_pairs(remaining,
                                                        compact: true)
          base_with_posts = attach_postscripts(base, subscripts, superscripts)
          Plurimath::Math::Function::Multiscript.new(base_with_posts)
        end
      end

      # MathML element: <mlabeledtr> - labeled row
      def mlabeledtr_to_mlabeledtr(labeledtr)
        children = ordered_children(labeledtr)
        content = children.filter_map { |child| mml_to_plurimath(child) }
        label = labeledtr.id && Plurimath::Math::Function::Text.new(labeledtr.id)
        Plurimath::Math::Function::Mlabeledtr.new(content, label)
      end

      # MathML element: <semantics> - semantics
      def semantics_to_semantics(semantics)
        children = ordered_children(semantics)
        content = filter_child(wrap_children(children.filter_map do |child|
          mml_to_plurimath(child)
        end))
        annotations = []
        annotations += build_annotation_entries(semantics.annotation_value,
                                                :annotation)
        annotations += build_annotation_entries(semantics.annotation_xml_value,
                                                :"annotation-xml")
        metas = captured_annotation_meta
        unless metas
          fallback = []
          fallback += build_annotation_meta(semantics.annotation_value,
                                            :annotation)
          fallback += build_annotation_meta(semantics.annotation_xml_value,
                                            :"annotation-xml")
          metas = fallback if fallback.any? { |meta| !meta.empty? }
        end
        Plurimath::Math::Function::Semantics.new(
          content,
          annotations.empty? ? nil : annotations,
          metas,
        )
      end

      # The captured metadata of the next semantics group, reordered to
      # match the annotation entries (annotation first, then annotation-xml).
      def captured_annotation_meta
        group = @annotation_groups&.shift
        return unless group

        ordered = group.select { |entry| entry["tag"] == "annotation" } +
          group.select { |entry| entry["tag"] == "annotation-xml" }
        metas = ordered.map do |entry|
          meta = entry.fetch("attributes").transform_keys(&:to_s)
          next {} unless semantic_annotation?(meta, entry["tag"])

          xml = entry["content_xml"]
          if entry["tag"] == "annotation-xml" && !xml.nil? && !xml.strip.empty?
            meta["content_xml"] = xml
          end
          meta
        end
        metas if metas.any? { |meta| !meta.empty? }
      end

      # MathML element: <maction> - read as the child it renders.
      # MathML 3 section 3.7.1: `selection` (default 1) is the 1-based index
      # of the child shown. An index that is not a valid child number falls
      # back to the first child, as MathML Core specifies.
      def maction_to_selected_child(action)
        children = content_children(action)
        return nil if children.empty?

        index = action.selection.to_s.strip
        index = index.match?(/\A\d+\z/) ? index.to_i : 1
        index = 1 unless index.between?(1, children.length)
        mml_to_plurimath(children[index - 1])
      end

      # MathML element: <mscarries> - carries
      def mscarries_to_scarries(scarries)
        children = ordered_children(scarries)
        content = children.filter_map { |child| mml_to_plurimath(child) }
        options = node_options(scarries, %i[position location])
        Plurimath::Math::Function::Scarries.new(wrap_children(content), options)
      end

      # MathML element: <mscarry> - carry
      # The legacy MathML flow treated <mscarry> as a layout marker inside
      # <mscarries>, so it was removed before AST construction.
      def mscarry_to_mscarry(_scarry)
        nil
      end

      # MathML element: <mprescripts> - prescripts marker
      # This is a marker element, returns nil (filtered out)
      def mprescripts_to_prescripts(_)
        nil
      end

      # MathML element: <mspace> - space
      def mspace_to_space(space)
        if space.linebreak && !space.linebreak.empty?
          return Plurimath::Math::Function::Linebreak.new(
            nil,
            { linebreak: space.linebreak },
          )
        end
        options = node_options(space, %i[width height depth])
        content = Plurimath::Math::Function::Mspace.new(
          options[:width],
          options[:height],
          options[:depth],
        )
        background = space.respond_to?(:mathbackground) ? space.mathbackground : nil
        if background && !background.empty?
          content = Plurimath::Math::Function::Color.new(
            Plurimath::Math::Function::Text.new(background),
            content,
            { backgroundcolor: true },
          )
        end
        content
      end

      def text_node_to_plurimath(text)
        return nil if text.nil? || text.match?(/\A[[:space:]]*\z/)

        mathml_symbol(text)
      end
    end
  end
end
