#import "runtime/document.typ": md2pdf-document, md2pdf-table-code, md2pdf-task-list
#import "runtime/theme.typ": horizontalrule, alert-box, literal-arrows

#let config = json("config.json")
#let md2pdf-alert = alert-box.with(lang: config.lang)
#let md2pdf-arrows = literal-arrows
#let md2pdf-table-code = md2pdf-table-code.with(config)
#let md2pdf-task-list = md2pdf-task-list.with(config)
#let title-supplied = $if(title)$true$else$false$endif$

#show: md2pdf-document.with(config: config, title-supplied: title-supplied)

$body$
