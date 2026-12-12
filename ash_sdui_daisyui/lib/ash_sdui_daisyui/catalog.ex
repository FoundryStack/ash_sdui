defmodule AshSDUIDaisyUI.Catalog.Spec do
  @moduledoc false

  # Turns a raw catalog row into an entry. Everything a renderer, the facade,
  # the SDUI registration, the tests, and the storybook page need is derived
  # here from the row; nothing is declared twice.

  @categories %{
    actions: AshSDUIDaisyUI.Components.Actions,
    data_display: AshSDUIDaisyUI.Components.DataDisplay,
    navigation: AshSDUIDaisyUI.Components.Navigation,
    feedback: AshSDUIDaisyUI.Components.Feedback,
    data_input: AshSDUIDaisyUI.Components.DataInput,
    layout: AshSDUIDaisyUI.Components.Layout,
    mockup: AshSDUIDaisyUI.Components.Mockup
  }

  def categories, do: @categories

  def entry({category, name, class, modifiers, example}) do
    camel = Macro.camelize(Atom.to_string(name))

    %{
      name: name,
      category: category,
      class: class,
      module: Map.fetch!(@categories, category),
      sdui_module: Module.concat(AshSDUIDaisyUI.SDUI, camel),
      component_name: "DaisyUI.#{camel}@v1",
      modifiers: Enum.map(modifiers, fn {key, classes} -> {key, values(classes, class)} end),
      example: example
    }
  end

  # `[{"primary", "btn-primary"}, ...]`: the value an author writes, derived
  # from the literal class. Class names stay literal in source so Tailwind's
  # scanner finds them.
  defp values(classes, base) do
    prefix = common_prefix(classes)

    Enum.map(classes, fn class ->
      value =
        if length(classes) > 1 and prefix != "",
          do: String.replace_prefix(class, prefix, ""),
          else: String.replace_prefix(class, base <> "-", "")

      {value, class}
    end)
  end

  defp common_prefix([first | rest]) do
    shared =
      Enum.reduce(rest, first, fn class, acc ->
        acc
        |> String.graphemes()
        |> Enum.zip(String.graphemes(class))
        |> Enum.take_while(fn {a, b} -> a == b end)
        |> Enum.map_join(fn {a, _} -> a end)
      end)

    case :binary.matches(shared, "-") do
      [] -> ""
      matches -> binary_part(shared, 0, elem(List.last(matches), 0) + 1)
    end
  end
end

defmodule AshSDUIDaisyUI.Catalog do
  @moduledoc """
  The one source of truth for the kit: every daisyUI 5 component, its
  category, its base class, its modifier classes, and an example.

  Each row yields, by derivation:

    * a Phoenix function component, `AshSDUIDaisyUI.Components.<name>/1`
    * an SDUI component module `AshSDUIDaisyUI.SDUI.<Name>` registered in
      `AshSDUI.Registry` as `"DaisyUI.<Name>@v1"`
    * one render test and one storybook tile

  Modifier values are derived from the literal class names: `color: "primary"`
  on a button selects `btn-primary`, `size: "sm"` selects `btn-sm`. A key may
  take a list (`style: ["outline", "soft"]`). Unknown values select nothing.
  Toggle-like modifiers (`btn-active`, `modal-open`, `drawer-open`, ...) live
  under `mode`; the key is not `state` because SDUI nodes receive the runtime
  `state`.

  Theming is the app's daisyUI theme: components use only daisyUI classes and
  semantic colors, never literal colors.
  """

  alias AshSDUIDaisyUI.Catalog.Spec

  @rows [
    # Actions
    {:actions, :button, "btn",
     [
       color:
         ~w(btn-neutral btn-primary btn-secondary btn-accent btn-info btn-success btn-warning btn-error),
       style: ~w(btn-outline btn-dash btn-soft btn-ghost btn-link),
       size: ~w(btn-xs btn-sm btn-md btn-lg btn-xl),
       shape: ~w(btn-wide btn-block btn-square btn-circle),
       mode: ~w(btn-active btn-disabled)
     ], %{text: "Button", color: "primary"}},
    {:actions, :dropdown, "dropdown",
     [
       placement:
         ~w(dropdown-start dropdown-center dropdown-end dropdown-top dropdown-bottom dropdown-left dropdown-right),
       mode: ~w(dropdown-hover dropdown-open)
     ], %{text: "Open", items: ["Item 1", "Item 2"]}},
    {:actions, :modal, "modal",
     [
       placement: ~w(modal-top modal-middle modal-bottom modal-start modal-end),
       mode: ~w(modal-open)
     ], %{id: "catalog-modal", title: "Hello", text: "Press ESC or click outside to close."}},
    {:actions, :swap, "swap", [style: ~w(swap-rotate swap-flip), mode: ~w(swap-active)],
     %{on: "ON", off: "OFF"}},
    {:actions, :theme_controller, "theme-controller", [],
     %{themes: ["light", "dark"], name: "theme"}},

    # Data display
    {:data_display, :accordion, "collapse", [icon: ~w(collapse-arrow collapse-plus)],
     %{
       name: "catalog-accordion",
       items: [%{title: "First", body: "One"}, %{title: "Second", body: "Two"}]
     }},
    {:data_display, :avatar, "avatar",
     [mode: ~w(avatar-online avatar-offline avatar-placeholder)], %{placeholder: "AS"}},
    {:data_display, :badge, "badge",
     [
       color:
         ~w(badge-neutral badge-primary badge-secondary badge-accent badge-info badge-success badge-warning badge-error),
       style: ~w(badge-outline badge-dash badge-soft badge-ghost),
       size: ~w(badge-xs badge-sm badge-md badge-lg badge-xl)
     ], %{text: "Badge", color: "secondary"}},
    {:data_display, :card, "card",
     [
       style: ~w(card-border card-dash),
       layout: ~w(card-side image-full),
       size: ~w(card-xs card-sm card-md card-lg card-xl)
     ], %{title: "Card title", text: "Card body", style: "border"}},
    {:data_display, :carousel, "carousel",
     [
       snap: ~w(carousel-start carousel-center carousel-end),
       direction: ~w(carousel-horizontal carousel-vertical)
     ], %{items: ["Slide 1", "Slide 2", "Slide 3"]}},
    {:data_display, :chat, "chat",
     [
       placement: ~w(chat-start chat-end),
       color:
         ~w(chat-bubble-neutral chat-bubble-primary chat-bubble-secondary chat-bubble-accent chat-bubble-info chat-bubble-success chat-bubble-warning chat-bubble-error)
     ], %{text: "It's over Anakin.", header: "Obi-Wan", placement: "start"}},
    {:data_display, :collapse, "collapse",
     [icon: ~w(collapse-arrow collapse-plus), mode: ~w(collapse-open collapse-close)],
     %{title: "Details", text: "Hidden content", icon: "arrow"}},
    {:data_display, :countdown, "countdown", [], %{values: [10, 24, 59]}},
    {:data_display, :diff, "diff", [], %{first: "Before", second: "After"}},
    {:data_display, :kbd, "kbd", [size: ~w(kbd-xs kbd-sm kbd-md kbd-lg kbd-xl)], %{text: "ctrl"}},
    {:data_display, :list, "list", [],
     %{title: "Most played", items: ["Dio Lupa", "Ellie Beilish"]}},
    {:data_display, :stat, "stats", [direction: ~w(stats-horizontal stats-vertical)],
     %{items: [%{title: "Downloads", value: "31K", desc: "Jan 1st - Feb 1st"}]}},
    {:data_display, :status, "status",
     [
       color:
         ~w(status-neutral status-primary status-secondary status-accent status-info status-success status-warning status-error),
       size: ~w(status-xs status-sm status-md status-lg status-xl)
     ], %{color: "success"}},
    {:data_display, :table, "table",
     [
       style: ~w(table-zebra table-pin-rows table-pin-cols),
       size: ~w(table-xs table-sm table-md table-lg table-xl)
     ],
     %{
       columns: [%{key: :name, label: "Name"}, %{key: :job, label: "Job"}],
       rows: [%{name: "Cy Ganderton", job: "Quality Control Specialist"}]
     }},
    {:data_display, :timeline, "timeline",
     [
       direction: ~w(timeline-vertical timeline-horizontal),
       style: ~w(timeline-compact timeline-snap-icon)
     ], %{items: [%{start: "1984", title: "First Macintosh"}, %{start: "1998", title: "iMac"}]}},

    # Navigation
    {:navigation, :breadcrumbs, "breadcrumbs", [],
     %{items: [%{label: "Home", href: "/"}, %{label: "Documents"}]}},
    {:navigation, :dock, "dock", [size: ~w(dock-xs dock-sm dock-md dock-lg dock-xl)],
     %{items: [%{label: "Home", active: true}, %{label: "Inbox"}], class: "relative"}},
    {:navigation, :link, "link",
     [
       color:
         ~w(link-neutral link-primary link-secondary link-accent link-info link-success link-warning link-error),
       style: ~w(link-hover)
     ], %{text: "Click me", href: "#"}},
    {:navigation, :menu, "menu",
     [
       direction: ~w(menu-vertical menu-horizontal),
       size: ~w(menu-xs menu-sm menu-md menu-lg menu-xl)
     ], %{title: "Title", items: [%{label: "Item 1", active: true}, %{label: "Item 2"}]}},
    {:navigation, :navbar, "navbar", [], %{:start => "daisyUI", :end => "Menu"}},
    {:navigation, :pagination, "join", [direction: ~w(join-vertical join-horizontal)],
     %{pages: 3, current: 2, event: "paginate"}},
    {:navigation, :steps, "steps",
     [
       direction: ~w(steps-vertical steps-horizontal),
       color:
         ~w(step-neutral step-primary step-secondary step-accent step-info step-success step-warning step-error)
     ], %{items: ["Register", "Choose plan", "Purchase"], current: 1, color: "primary"}},
    {:navigation, :tab, "tabs",
     [
       style: ~w(tabs-box tabs-border tabs-lift),
       size: ~w(tabs-xs tabs-sm tabs-md tabs-lg tabs-xl),
       placement: ~w(tabs-top tabs-bottom)
     ], %{items: [%{label: "Tab 1"}, %{label: "Tab 2", active: true}], style: "box"}},

    # Feedback
    {:feedback, :alert, "alert",
     [
       color: ~w(alert-info alert-success alert-warning alert-error),
       style: ~w(alert-outline alert-dash alert-soft),
       direction: ~w(alert-vertical alert-horizontal)
     ], %{text: "Your purchase has been confirmed!", color: "success"}},
    {:feedback, :loading, "loading",
     [
       style:
         ~w(loading-spinner loading-dots loading-ring loading-ball loading-bars loading-infinity),
       size: ~w(loading-xs loading-sm loading-md loading-lg loading-xl)
     ], %{style: "spinner"}},
    {:feedback, :progress, "progress",
     [
       color:
         ~w(progress-neutral progress-primary progress-secondary progress-accent progress-info progress-success progress-warning progress-error)
     ], %{value: 40, max: 100, color: "primary"}},
    {:feedback, :radial_progress, "radial-progress", [], %{value: 70}},
    {:feedback, :skeleton, "skeleton", [], %{class: "h-32 w-32"}},
    {:feedback, :toast, "toast",
     [
       placement: ~w(toast-start toast-center toast-end toast-top toast-middle toast-bottom)
     ], %{items: [%{text: "Message sent.", color: "success"}], class: "static"}},
    {:feedback, :tooltip, "tooltip",
     [
       placement: ~w(tooltip-top tooltip-bottom tooltip-left tooltip-right),
       color:
         ~w(tooltip-neutral tooltip-primary tooltip-secondary tooltip-accent tooltip-info tooltip-success tooltip-warning tooltip-error),
       mode: ~w(tooltip-open)
     ], %{tip: "hello", text: "Hover me"}},

    # Data input
    {:data_input, :calendar, "cally", [], %{value: "2026-12-11"}},
    {:data_input, :checkbox, "checkbox",
     [
       color:
         ~w(checkbox-neutral checkbox-primary checkbox-secondary checkbox-accent checkbox-info checkbox-success checkbox-warning checkbox-error),
       size: ~w(checkbox-xs checkbox-sm checkbox-md checkbox-lg checkbox-xl)
     ], %{name: "agree", checked: true}},
    {:data_input, :fieldset, "fieldset", [],
     %{legend: "Page title", hint: "You can edit page title later on from settings"}},
    {:data_input, :file_input, "file-input",
     [
       color:
         ~w(file-input-neutral file-input-primary file-input-secondary file-input-accent file-input-info file-input-success file-input-warning file-input-error),
       style: ~w(file-input-ghost),
       size: ~w(file-input-xs file-input-sm file-input-md file-input-lg file-input-xl)
     ], %{name: "upload"}},
    {:data_input, :filter, "filter", [],
     %{name: "frameworks", options: ["Svelte", "Vue", "React"]}},
    {:data_input, :label, "label", [], %{text: "https://", placeholder: "daisyui.com"}},
    {:data_input, :radio, "radio",
     [
       color:
         ~w(radio-neutral radio-primary radio-secondary radio-accent radio-info radio-success radio-warning radio-error),
       size: ~w(radio-xs radio-sm radio-md radio-lg radio-xl)
     ], %{name: "plan", options: ["Basic", "Pro"], value: "Pro"}},
    {:data_input, :range, "range",
     [
       color:
         ~w(range-neutral range-primary range-secondary range-accent range-info range-success range-warning range-error),
       size: ~w(range-xs range-sm range-md range-lg range-xl)
     ], %{name: "volume", value: 40, min: 0, max: 100}},
    {:data_input, :rating, "rating",
     [size: ~w(rating-xs rating-sm rating-md rating-lg rating-xl), half: ~w(rating-half)],
     %{name: "rating", value: 3, max: 5}},
    {:data_input, :select, "select",
     [
       color:
         ~w(select-neutral select-primary select-secondary select-accent select-info select-success select-warning select-error),
       style: ~w(select-ghost),
       size: ~w(select-xs select-sm select-md select-lg select-xl)
     ], %{name: "color", prompt: "Pick a color", options: ["Crimson", "Amber"]}},
    {:data_input, :input, "input",
     [
       color:
         ~w(input-neutral input-primary input-secondary input-accent input-info input-success input-warning input-error),
       style: ~w(input-ghost),
       size: ~w(input-xs input-sm input-md input-lg input-xl)
     ], %{name: "title", placeholder: "Type here"}},
    {:data_input, :textarea, "textarea",
     [
       color:
         ~w(textarea-neutral textarea-primary textarea-secondary textarea-accent textarea-info textarea-success textarea-warning textarea-error),
       style: ~w(textarea-ghost),
       size: ~w(textarea-xs textarea-sm textarea-md textarea-lg textarea-xl)
     ], %{name: "bio", placeholder: "Bio"}},
    {:data_input, :toggle, "toggle",
     [
       color:
         ~w(toggle-neutral toggle-primary toggle-secondary toggle-accent toggle-info toggle-success toggle-warning toggle-error),
       size: ~w(toggle-xs toggle-sm toggle-md toggle-lg toggle-xl)
     ], %{name: "notify", checked: true}},
    {:data_input, :validator, "validator", [],
     %{name: "email", type: "email", required: true, hint: "Enter a valid email address"}},

    # Layout
    {:layout, :divider, "divider",
     [
       color:
         ~w(divider-neutral divider-primary divider-secondary divider-accent divider-success divider-warning divider-info divider-error),
       direction: ~w(divider-vertical divider-horizontal),
       placement: ~w(divider-start divider-end)
     ], %{text: "OR"}},
    {:layout, :drawer, "drawer", [placement: ~w(drawer-end), mode: ~w(drawer-open)],
     %{id: "catalog-drawer", text: "Page content", side: "Sidebar"}},
    {:layout, :footer, "footer",
     [direction: ~w(footer-horizontal footer-vertical), placement: ~w(footer-center)],
     %{text: "Copyright 2026"}},
    {:layout, :hero, "hero", [],
     %{title: "Hello there", text: "Provident cupiditate voluptatem."}},
    {:layout, :indicator, "indicator",
     [
       horizontal: ~w(indicator-start indicator-center indicator-end),
       vertical: ~w(indicator-top indicator-middle indicator-bottom)
     ], %{item: "new", text: "content"}},
    {:layout, :join, "join", [direction: ~w(join-vertical join-horizontal)],
     %{items: ["Button", "Button", "Button"]}},
    {:layout, :mask, "mask",
     [
       shape:
         ~w(mask-squircle mask-heart mask-hexagon mask-hexagon-2 mask-decagon mask-pentagon mask-diamond mask-square mask-circle mask-star mask-star-2 mask-triangle mask-triangle-2 mask-triangle-3 mask-triangle-4),
       half: ~w(mask-half-1 mask-half-2)
     ], %{shape: "squircle", text: "Mask", class: "bg-primary text-primary-content w-24 h-24"}},
    {:layout, :stack, "stack", [placement: ~w(stack-top stack-bottom stack-start stack-end)],
     %{items: ["A", "B", "C"]}},

    # Mockups
    {:mockup, :mockup_browser, "mockup-browser", [],
     %{url: "https://daisyui.com", text: "Hello!"}},
    {:mockup, :mockup_code, "mockup-code", [], %{lines: ["npm i daisyui", "installing..."]}},
    {:mockup, :mockup_phone, "mockup-phone", [], %{text: "Hi."}},
    {:mockup, :mockup_window, "mockup-window", [], %{text: "Hello!"}}
  ]

  @entries Enum.map(@rows, &Spec.entry/1)
  @by_name Map.new(@entries, &{&1.name, &1})

  @doc "Every catalog entry, in daisyUI documentation order."
  def entries, do: @entries

  @doc "The entry for a component name."
  def fetch!(name), do: Map.fetch!(@by_name, name)

  @doc "The categories in documentation order with their entries."
  def by_category do
    @entries
    |> Enum.chunk_by(& &1.category)
    |> Enum.map(fn [first | _] = entries -> {first.category, entries} end)
  end

  @doc "The base class of a component."
  def class(name), do: fetch!(name).class

  @doc """
  The modifier classes the assigns select for a component, in catalog order.

      iex> AshSDUIDaisyUI.Catalog.modifier_classes(:button, %{color: "primary", size: :sm})
      ["btn-primary", "btn-sm"]
  """
  def modifier_classes(name, assigns) do
    Enum.flat_map(fetch!(name).modifiers, fn {key, values} ->
      assigns
      |> Map.get(key)
      |> List.wrap()
      |> Enum.map(&lookup(values, &1))
      |> Enum.reject(&is_nil/1)
    end)
  end

  @doc "The modifier class a single key and value select, or nil."
  def modifier_class(name, key, value) do
    case List.keyfind(fetch!(name).modifiers, key, 0) do
      {^key, values} -> lookup(values, value)
      nil -> nil
    end
  end

  defp lookup(values, value) when is_binary(value) or is_number(value) or is_atom(value) do
    value = to_string(value)

    Enum.find_value(values, fn
      {^value, class} -> class
      _ -> nil
    end)
  end

  # Runtime assigns such as SDUI `state` structs never select a class.
  defp lookup(_values, _value), do: nil

  @doc "A one-line description of an entry's modifiers, used in docs and the storybook page."
  def describe(%{modifiers: modifiers}) do
    Enum.map_join(modifiers, "; ", fn {key, values} ->
      "#{key}: " <> Enum.map_join(values, ", ", &elem(&1, 0))
    end)
  end
end
