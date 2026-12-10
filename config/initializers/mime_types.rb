Mime::Type.register "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet", :xlsx unless Mime[:xlsx]
# The help guides as Markdown, for AI assistants (ADR-084).
Mime::Type.register "text/markdown", :md unless Mime[:md]
