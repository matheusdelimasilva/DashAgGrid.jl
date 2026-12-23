# DashAgGrid.jl

[Dash AG Grid](https://dash.plotly.com/dash-ag-grid) (AG Grid 31.x) for Julia, for the
modernized Dash.jl fork (`Dash` 1.6, Dash 4 renderer). Python Dash deprecated `DataTable`;
this is the maintained replacement. It exports one component, `dag_aggrid`, and takes the
same props as Python's `dash_ag_grid.AgGrid`.

Bundled: `dash-ag-grid` **31.3.1** (AG Grid community/enterprise 31.3.x), MIT licensed.

## Example

```julia
using Dash, DashAgGrid

rows = [
    (make = "Toyota",  model = "Celica",  price = 35000),
    (make = "Ford",    model = "Mondeo",  price = 32000),
    (make = "Porsche", model = "Boxster", price = 72000),
]

app = dash()
app.layout = html_div([
    dag_aggrid(
        id = "grid",
        rowData = rows,
        columnDefs = [(field = "make", filter = true), (field = "model",), (field = "price", sortable = true)],
        dashGridOptions = (rowSelection = "multiple",),
        getRowId = "params.data.model",
        style = (height = "250px", width = "100%"),   # the grid needs a height
    ),
    html_div(id = "out"),
])

callback!(app, Output("out", "children"), Input("grid", "cellClicked")) do cell
    isnothing(cell) ? "Click a cell" : "You clicked $(cell.colId) = $(cell.value)"
end

run_server(app, "127.0.0.1", 8050)
```

Same file: [`examples/basic.jl`](examples/basic.jl).

Props with JavaScript behaviour (`getRowId`, `valueFormatter`, `cellRenderer`, ...) are strings, as in
Python: `getRowId = "params.data.model"`, `(field = "price", valueFormatter = Dict("function" => "d3.format(',.0f')(params.value)"))`.
Use `dangerously_allow_code = true` for arbitrary JS expressions and
`dashGridOptions = (rowModelType = "infinite",)` / `rowModelType = "infinite"` for server-side data.
Enterprise features need `enableEnterpriseModules = true` and a `licenseKey`.
A theme class goes in `className` (default `"ag-theme-alpine"`).

## How it works

* `deps/` holds `dash_ag_grid.min.js` (the only `<script>` tag), the webpack async chunks
  `async-community.js` / `async-enterprise.js` and the source maps.
* `__init__` registers a `DashBase.ResourcePkg("dash_ag_grid", ...)`. The chunks are registered with
  `async = :true`, so they are **served** at `/_dash-component-suites/dash_ag_grid/async-*.js`, which is where the
  bundle's webpack runtime requests them (the directory of its own script URL), but not put in the index page.
  The fork needs no changes for this; it's the same mechanism it uses for dcc's `async-*.js`.
* `src/jl/dag_aggrid.jl` is generated from `metadata.json` (49 props, no wildcard props).

### Dependency choice

`DashAgGrid` depends only on `DashBase = "1"`, not on `Dash`. It only needs `Component`,
`ResourcePkg`, `Resource` and `register_package`, which live in `DashBase`; the fork's `Dash` depends on
the same `DashBase`, so both share one registry. This keeps the package light, avoids coupling it to Dash's
version and gives no precompile cycle. (The registered `DashBootstrapComponents` depends on `Dash` because
it was generated against the older DashBase 0.1 API.) `Dash` is only a test dependency.

## Regenerating for a newer AG Grid release

```sh
# 1. get the Python wheel of the release you want (it contains the JS bundle and metadata.json)
mkdir -p /tmp/dag && cd /tmp/dag && python3 -m pip download dash-ag-grid==<version> --no-deps -d whl && unzip -qo whl/*.whl
# 2. regenerate deps/, src/ and the version in Project.toml (add --no-maps to leave out source maps, ~12 MB)
cd <this repo> && julia --project=scripts -e 'using Pkg; Pkg.instantiate()'
julia --project=scripts scripts/generate.jl /tmp/dag/dash_ag_grid
# 3. run the tests (update the expected prop list / version in test/runtests.jl if props changed)
julia --project=. -e 'using Pkg; Pkg.test()'
```

`scripts/generate.jl` also accepts the installed Python package folder
(`.../site-packages/dash_ag_grid`) or an unpacked npm tarball's `dash_ag_grid/` folder.

> **Use 31.3.1 or newer with Dash 3/4 renderers.** `dash-ag-grid` 31.2.0 reads
> `prevProps.loading_state.is_loading` in `componentDidUpdate`; `loading_state` was removed from component props
> in Dash 3, so with 31.2.0 the grid crashes right after mounting on this fork's renderer. 31.3.0+ guards it.

## Tests

`test/runtests.jl` builds an app, drives it through `make_handler` (index HTML, bundle + async chunk
responses, layout JSON, dependencies, callbacks on `cellClicked` and `selectedRows`). It needs `Dash`
(the fork) in the environment:

```sh
julia --project=<env with Dash and DashAgGrid developed> -e 'using Pkg; Pkg.test("DashAgGrid")'
```
