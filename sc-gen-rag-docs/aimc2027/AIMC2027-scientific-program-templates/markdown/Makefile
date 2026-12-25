# Build the AIMC 2027 paper from Markdown.
# Needs: pandoc (3.x) and a LaTeX distribution with pdflatex, biber, latexmk
#        and the biblatex and biblatex-apa packages.
#   make        -> aimc2027.pdf
#   make tex    -> aimc2027.tex only (e.g. to upload to Overleaf)
#   make html   -> aimc2027.html (web version)
#   make clean

PAPER = aimc2027

all: $(PAPER).pdf

tex: $(PAPER).tex

$(PAPER).tex: $(PAPER).md references.bib pandoc/aimc2027.latex pandoc/aimc2027.lua
	pandoc $(PAPER).md --biblatex --lua-filter=pandoc/aimc2027.lua \
	  --template=pandoc/aimc2027.latex -o $(PAPER).tex

$(PAPER).pdf: $(PAPER).tex aimc2027.cls references.bib
	latexmk -pdf -interaction=nonstopmode $(PAPER).tex

html: $(PAPER).md references.bib
	pandoc $(PAPER).md --standalone --citeproc --csl=pandoc/apa.csl \
	  --number-sections --css=pandoc/aimc2027.css --mathml \
	  --metadata link-citations=true -o $(PAPER).html

clean:
	latexmk -C $(PAPER).tex
	rm -f $(PAPER).tex $(PAPER).html $(PAPER).bbl
