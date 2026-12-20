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
        columnDefs = [
            (field = "make", filter = true),
            (field = "model",),
            (field = "price", sortable = true),
        ],
        defaultColDef = (resizable = true,),
        dashGridOptions = (rowSelection = "multiple",),
        getRowId = "params.data.model",
        style = (height = "250px", width = "100%"),
    ),
    html_div(id = "out"),
])

callback!(app, Output("out", "children"), Input("grid", "cellClicked")) do cell
    isnothing(cell) ? "Click a cell" : "You clicked $(cell.colId) = $(cell.value)"
end

run_server(app, "127.0.0.1", parse(Int, get(ENV, "PORT", "8050")))
