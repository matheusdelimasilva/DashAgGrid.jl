using Test
using Dash, DashAgGrid
using DashBase
import HTTP, JSON3

const handle = Dash.HttpHelpers.handle
get(handler, path; headers = Pair{String,String}[]) = handle(handler, HTTP.Request("GET", path, headers))
body(res) = String(copy(res.body))
ctype(res) = HTTP.header(res, "Content-Type")

const ROWS = [
    (make = "Toyota", model = "Celica", price = 35000),
    (make = "Ford", model = "Mondeo", price = 32000),
    (make = "Porsche", model = "Boxster", price = 72000),
]
const COLS = [
    (field = "make", filter = true),
    (field = "model",),
    (field = "price", sortable = true),
]

function make_app()
    app = dash()
    app.layout = html_div([
        dag_aggrid(
            id = "grid",
            rowData = ROWS,
            columnDefs = COLS,
            defaultColDef = (resizable = true, sortable = true),
            dashGridOptions = (rowSelection = "multiple", animateRows = false),
            getRowId = "params.data.model",
            className = "ag-theme-alpine",
            style = (height = "300px", width = "100%"),
        ),
        html_div(id = "out"),
    ])
    callback!(app, Output("out", "children"), Input("grid", "cellClicked")) do cell
        isnothing(cell) ? "nothing" : "clicked $(cell.colId)=$(cell.value)"
    end
    callback!(app, Output("out", "title"), Input("grid", "selectedRows")) do rows
        isnothing(rows) ? "none" : string(length(rows), " selected")
    end
    return app
end

@testset "DashAgGrid" begin

    @testset "component" begin
        c = dag_aggrid(id = "g", rowData = ROWS)
        @test c isa DashBase.Component
        @test DashBase.get_type(c) == "AgGrid"
        @test DashBase.get_namespace(c) == "dash_ag_grid"
        @test c.id == "g"
        @test length(c.rowData) == 3

        # every prop in metadata.json is accepted (49 props, setProps excluded)
        props = [:id, :cellClicked, :cellDoubleClicked, :cellRendererData, :cellValueChanged,
                 :className, :columnDefs, :columnSize, :columnSizeOptions, :columnState,
                 :csvExportParams, :dangerously_allow_code, :dashGridOptions, :defaultColDef,
                 :deleteSelectedRows, :deselectAll, :detailCellRendererParams,
                 :enableEnterpriseModules, :eventData, :eventListeners, :exportDataAsCsv, :filterModel,
                 :getDetailRequest, :getDetailResponse, :getRowId, :getRowStyle,
                 :getRowsRequest, :getRowsResponse, :licenseKey, :masterDetail,
                 :paginationGoTo, :paginationInfo, :persisted_props, :persistence,
                 :persistence_type, :resetColumnState, :rowClass, :rowClassRules, :rowData,
                 :rowModelType, :rowStyle, :rowTransaction, :scrollTo, :selectAll,
                 :selectedRows, :style, :suppressDragLeaveHidesColumns, :updateColumnState,
                 :virtualRowData]
        @test length(props) == 49
        for p in props
            @test hasproperty(c, p)
        end
        @test !hasproperty(c, :setProps)
        @test_throws ErrorException dag_aggrid(notAProp = 1)

        @test occursin("rowData", string(@doc dag_aggrid))
        @test DashAgGrid.version == "31.3.1"
    end

    @testset "resources registered" begin
        pkg = DashBase.main_registry().components["dash_ag_grid"]
        @test pkg.version == DashAgGrid.version
        @test isdir(pkg.path)
        rels = [only(DashBase.get_relative_path(r)) for r in pkg.resources]
        for f in ("dash_ag_grid.min.js", "async-community.js", "async-enterprise.js")
            @test f in rels
            @test isfile(joinpath(pkg.path, f))
        end
        asyncs = [only(r.relative_package_path) for r in pkg.resources if r.async == :eager]
        @test sort(asyncs) == ["async-community.js", "async-enterprise.js"]
    end

    handler = make_handler(make_app())

    @testset "index html" begin
        res = get(handler, "/")
        @test res.status == 200
        html = body(res)
        m = match(r"<script src=\"(/_dash-component-suites/dash_ag_grid/dash_ag_grid[^\"]*\.min\.js)\"", html)
        @test m !== nothing
        # async chunks must NOT be script tags (the bundle loads them on demand)
        @test !occursin("async-community", html)
        @test !occursin("async-enterprise", html)
        # third-party suites load before the renderer
        @test first(findfirst("dash_ag_grid/dash_ag_grid.v", html)) < first(findfirst("dash_renderer/dash-renderer/build/dash_renderer", html))
        global bundle_url = m.captures[1]
    end

    @testset "bundle and async chunks served" begin
        res = get(handler, bundle_url)   # fingerprinted URL, as emitted in the index
        @test res.status == 200
        @test occursin("javascript", ctype(res))
        @test length(res.body) == filesize(joinpath(DashBase.main_registry().components["dash_ag_grid"].path, "dash_ag_grid.min.js"))

        # plain URL
        res = get(handler, "/_dash-component-suites/dash_ag_grid/dash_ag_grid.min.js")
        @test res.status == 200
        @test occursin("javascript", ctype(res))

        # the paths the webpack runtime asks for: <dir of main script>/async-<name>.js, unfingerprinted
        for chunk in ("async-community.js", "async-enterprise.js")
            res = get(handler, "/_dash-component-suites/dash_ag_grid/$chunk")
            @test res.status == 200
            @test occursin("javascript", ctype(res))
            @test length(res.body) > 100_000
            etag = HTTP.header(res, "ETag")
            res2 = get(handler, "/_dash-component-suites/dash_ag_grid/$chunk", headers = ["If-None-Match" => etag])
            @test res2.status == 304
        end

        # source maps are served too (dynamic resources)
        res = get(handler, "/_dash-component-suites/dash_ag_grid/async-community.js.map")
        @test res.status == 200

        # unknown file in the namespace is a 404, not a path escape
        @test get(handler, "/_dash-component-suites/dash_ag_grid/nope.js").status == 404
        @test get(handler, "/_dash-component-suites/dash_ag_grid/../Project.toml").status == 404
    end

    @testset "layout json" begin
        res = get(handler, "/_dash-layout")
        @test res.status == 200
        layout = JSON3.read(body(res))
        grid = layout.props.children[1]
        @test grid.type == "AgGrid"
        @test grid.namespace == "dash_ag_grid"
        @test grid.props.id == "grid"
        @test length(grid.props.rowData) == 3
        @test grid.props.rowData[1].make == "Toyota"
        @test grid.props.columnDefs[1].field == "make"
        @test grid.props.dashGridOptions.rowSelection == "multiple"
        @test grid.props.getRowId == "params.data.model"
        @test grid.props.className == "ag-theme-alpine"
        @test grid.props.style.height == "300px"
    end

    @testset "dependencies" begin
        deps = JSON3.read(body(get(handler, "/_dash-dependencies")))
        inputs = [(i.id, i.property) for d in deps for i in d.inputs]
        @test ("grid", "cellClicked") in inputs
        @test ("grid", "selectedRows") in inputs
    end

    function post_callback(handler, out, id, prop, value)
        payload = JSON3.write((
            output = "$(out.id).$(out.prop)",
            outputs = (id = out.id, property = out.prop),
            inputs = [(id = id, property = prop, value = value)],
            changedPropIds = ["$id.$prop"],
        ))
        return handle(handler, HTTP.Request("POST", "/_dash-update-component",
            ["Content-Type" => "application/json"], payload))
    end

    @testset "callbacks" begin
        cell = (value = 35000, colId = "price", rowIndex = 0, rowId = "Celica", timestamp = 1)
        res = post_callback(handler, (id = "out", prop = "children"), "grid", "cellClicked", cell)
        @test res.status == 200
        @test JSON3.read(body(res)).response.out.children == "clicked price=35000"

        res = post_callback(handler, (id = "out", prop = "title"), "grid", "selectedRows",
                            [ROWS[1], ROWS[3]])
        @test res.status == 200
        @test JSON3.read(body(res)).response.out.title == "2 selected"
    end

    @testset "serve_locally = false uses unpkg for the bundle" begin
        app = dash(serve_locally = false)
        app.layout = dag_aggrid(id = "g", rowData = ROWS, columnDefs = COLS)
        html = body(get(make_handler(app), "/"))
        @test occursin("https://unpkg.com/dash-ag-grid@$(DashAgGrid.version)/dash_ag_grid/dash_ag_grid.min.js", html)
    end
end
