# frozen_string_literal: true

require_relative 'test_helper'

##
# The generator walks the document itself, and escapes what it walks, but a
# fragment returned by an object's #to_json is pre-encoded JSON that it appends
# as it is. These tests hold the generator to the guarantee it makes: when
# script_safe or ascii_only is enabled, a fragment that holds what the option
# would have escaped is refused rather than inserted.
#
# The check lives in the C generator; the engines that ship a generator of
# their own have no test here.
if RUBY_ENGINE == "ruby"
  class JSONGeneratorFallbackTest < Test::Unit::TestCase
    include JSON

    # The widespread idiom: #to_json drops the state the generator hands it.
    class Legacy
      def initialize(name)
        @name = name
      end

      def as_json(*)
        {"name" => @name}
      end

      def to_json(*)
        as_json.to_json
      end
    end

    # The pattern README.md documents: #to_json forwards the state.
    class Forwarding
      def initialize(name)
        @name = name
      end

      def to_json(state)
        JSON::State.from_state(state).generate({"name" => @name})
      end
    end

    def test_without_the_options_the_fragment_is_inserted_as_it_is
      json = JSON.generate({"u" => Legacy.new("</script>")})
      assert_equal('{"u":{"name":"</script>"}}', json)
    end

    def test_script_safe_refuses_a_closing_script_tag
      error = assert_raise(GeneratorError) do
        JSON.generate({"u" => Legacy.new("</script><script>alert(1)</script>")}, script_safe: true)
      end
      assert_match(/not script safe/, error.message)
      assert_match(/#to_json must forward the state/, error.message)
    end

    def test_script_safe_refuses_an_opening_script_tag
      assert_raise(GeneratorError) do
        JSON.generate({"u" => Legacy.new("<ScRiPt>alert(1)</ScRiPt>")}, script_safe: true)
      end
    end

    def test_script_safe_refuses_an_html_comment
      assert_raise(GeneratorError) do
        JSON.generate({"u" => Legacy.new("<!-- comment -->")}, script_safe: true)
      end
    end

    def test_script_safe_accepts_a_less_than_that_is_not_a_tag
      json = JSON.generate({"u" => Legacy.new("1 < 2")}, script_safe: true)
      assert_equal('{"u":{"name":"1 < 2"}}', json)
    end

    def test_script_safe_accepts_a_forwarding_to_json
      json = JSON.generate({"u" => Forwarding.new("</script>")}, script_safe: true)
      assert_equal('{"u":{"name":"\u003c/script>"}}', json)
    end

    def test_script_safe_accepts_the_default_to_json
      json = JSON.generate({"o" => Object.new}, script_safe: true)
      assert_match(/\A\{"o":"#<Object:0x[0-9a-f]+>"\}\z/, json)
    end

    def test_ascii_only_refuses_non_ascii_output
      error = assert_raise(GeneratorError) do
        JSON.generate({"u" => Legacy.new("caf\u00e9")}, ascii_only: true)
      end
      assert_match(/not ASCII only/, error.message)
      assert_match(/#to_json must forward the state/, error.message)
    end

    def test_ascii_only_refuses_a_line_separator
      assert_raise(GeneratorError) do
        JSON.generate({"u" => Legacy.new("a\u2028b")}, ascii_only: true)
      end
    end

    def test_ascii_only_accepts_ascii_output
      json = JSON.generate({"u" => Legacy.new("cafe")}, ascii_only: true)
      assert_equal('{"u":{"name":"cafe"}}', json)
    end

    def test_ascii_only_accepts_a_forwarding_to_json
      json = JSON.generate({"u" => Forwarding.new("caf\u00e9")}, ascii_only: true)
      assert_equal('{"u":{"name":"caf\u00e9"}}', json)
    end

    def test_pretty_generate_refuses_too
      assert_raise(GeneratorError) do
        JSON.pretty_generate({"u" => Legacy.new("</script>")}, script_safe: true)
      end
    end

    def test_dump_into_an_io_refuses_too
      io = StringIO.new
      assert_raise(GeneratorError) do
        JSON.dump({"u" => Legacy.new("</script>")}, io, script_safe: true)
      end
    end

    def test_state_generate_refuses_too
      state = JSON::State.new(script_safe: true)
      assert_raise(GeneratorError) { state.generate({"u" => Legacy.new("</script>")}) }
    end

    def test_a_fragment_is_still_inserted_as_it_is
      json = JSON.generate({"f" => JSON::Fragment.new('"</script>"')}, script_safe: true)
      assert_equal('{"f":"</script>"}', json)
    end
  end
end
