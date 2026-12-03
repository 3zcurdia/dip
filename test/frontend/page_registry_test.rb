require "test_helper"
require "json"
require "pathname"

# The Inertia page registry in app/frontend/entrypoints/inertia.jsx is written
# by hand (esbuild has no import.meta.glob), so it can drift away from the
# pages on disk and from the components the controllers render.
#
# A missing entry is invisible server-side: the page payload is still
# delivered correctly and the browser only shows a blank page, so no other
# assertion in the suite fails. These tests keep the registry honest.
class PageRegistryTest < ActiveSupport::TestCase
  ENTRYPOINT = Rails.root.join("app/frontend/entrypoints/inertia.jsx")
  PAGES_DIR = Rails.root.join("app/frontend/pages")
  CONTROLLERS_DIR = Rails.root.join("app/controllers")
  ENTRYPOINT_LABEL = "app/frontend/entrypoints/inertia.jsx"

  test "every page file is registered in the Inertia page registry" do
    on_disk = page_files
    registered = registered_components

    unregistered = on_disk.keys - registered.keys
    assert_empty unregistered,
      "Page(s) not registered in #{ENTRYPOINT_LABEL}: #{unregistered.join(', ')}"

    dangling = registered.keys - on_disk.keys
    assert_empty dangling,
      "Registry entry(s) with no page file: #{dangling.join(', ')}"
  end

  test "every registered component points at the page file it names" do
    on_disk = page_files
    registered = registered_components

    registered.each do |component, path|
      assert_equal on_disk[component], path,
        "Registry entry '#{component}' does not point at app/frontend/pages/#{component}.jsx"
    end
  end

  test "every registry entry imports a file that exists" do
    registered_components.each do |component, path|
      assert path&.exist?,
        "Registry entry '#{component}' imports #{path.inspect}, which does not exist"
    end
  end

  test "every component a controller renders is registered" do
    registered = registered_components

    rendered_components.each do |component|
      assert registered.key?(component),
        "A controller renders '#{component}' but it is not registered in #{ENTRYPOINT_LABEL}"
    end
  end

  test "the esbuild build script uses the automatic JSX runtime" do
    build_script = JSON.parse(Rails.root.join("package.json").read).dig("scripts", "build").to_s

    assert_includes build_script, "--jsx=automatic",
      "esbuild must use --jsx=automatic. The classic transform compiles JSX to " \
      "React.createElement and the pages never import React, so every page renders blank."
  end

  private
    # Every page file on disk, keyed by its component name ("alerts/index").
    def page_files
      Dir.glob(PAGES_DIR.join("**/*.jsx")).sort.to_h do |path|
        component = Pathname(path).relative_path_from(PAGES_DIR).to_s.delete_suffix(".jsx")
        [ component, Pathname(path) ]
      end
    end

    # The registry as the browser will see it: component name => imported file.
    def registered_components
      source = ENTRYPOINT.read
      imports = source.scan(/import\s+(\w+)\s+from\s+'([^']+)'/).to_h
      registry = source[/const\s+pages\s*=\s*\{(.*?)\n\}/m, 1].to_s

      registry.scan(/'([^']+)'\s*:\s*(\w+)/).to_h do |component, identifier|
        import = imports[identifier]
        path = import && ENTRYPOINT.dirname.join(import).cleanpath
        [ component, path ]
      end
    end

    # Every component name the controllers render. The hash form of
    # `render inertia:` names the component after the controller and action.
    def rendered_components
      Dir.glob(CONTROLLERS_DIR.join("**/*_controller.rb")).sort.flat_map do |path|
        controller = Pathname(path).relative_path_from(CONTROLLERS_DIR).to_s.delete_suffix("_controller.rb")
        action = nil
        components = []

        File.read(path).each_line do |line|
          if (match = line.match(/^\s*def\s+(?:self\.)?(\w+)/))
            action = match[1]
          elsif (match = line.match(/render[\s(]+inertia:\s*["']([^"']+)["']/))
            components << match[1]
          elsif line.match?(/render[\s(]+inertia:\s*\{/) && action
            components << "#{controller}/#{action}"
          end
        end

        components
      end
    end
end
