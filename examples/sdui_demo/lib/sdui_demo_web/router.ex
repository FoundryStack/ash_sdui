defmodule SduiDemoWeb.Router do
  use SduiDemoWeb, :router
  import PhoenixStorybook.Router
  import AshSDUI.Routes

  pipeline :browser do
    plug(:accepts, ["html"])
    plug(:fetch_session)
    plug(:fetch_live_flash)
    plug(:put_root_layout, html: {SduiDemoWeb.Layouts, :root})
    plug(:protect_from_forgery)
    plug(:put_secure_browser_headers)
  end

  scope "/" do
    storybook_assets()
  end

  scope "/", SduiDemoWeb do
    pipe_through(:browser)

    live("/", Live.DemoLive)
    live("/posts", Live.PostsLive)
    live("/posts/generated", Live.GeneratedPostsLive)
    live("/posts/generated/:id", Live.GeneratedPostShowLive)
    live("/live/feed", Live.LiveFeedLive)
    live("/live/hybrid", Live.LiveHybridLive)
    live("/live/metrics", Live.LiveMetricsLive)
    live("/live/selection", Live.LiveSelectionLive)
    live("/live/workflow", Live.LiveWorkflowLive)
    live("/posts/new", Live.PostFormLive, :new)
    live("/posts/:id", Live.PostShowLive)
    live("/posts/:id/edit", Live.PostFormLive, :edit)
    live("/sales/orders/:id", Live.SalesOrderLive, :edit)
    live("/layouts/raw-tree", Live.RawTreeLive)
    live("/layouts/code", Live.CodeLayoutLive)
    live("/layouts/persisted", Live.PersistedLayoutLive)
    live("/layouts/manage", Live.LayoutAdminLive)
    live("/daisyui", Live.DaisyUILive)
    live("/budgets/:id/indicators", Live.BudgetIndicatorsLive)
    live("/treasury/calendar", Live.PaymentCalendarLive)

    live_storybook("/storybook", backend_module: SduiDemoWeb.Storybook)
  end

  # Derived screens: every SduiDemo.Blog resource is served by one shell LiveView
  # behind this one route, with no UI module and no LiveView per screen. Paths are
  # layer stacks (/derived/posts/ID/comments). The Post screens merge
  # SduiDemo.UI.Resources.PostUI over the derived declaration.
  scope "/derived" do
    pipe_through(:browser)

    ash_sdui_routes(SduiDemo.Blog,
      ui: %{SduiDemo.Blog.Post => SduiDemo.UI.Resources.PostUI},
      presentation: :miller
    )
  end
end
