#!/usr/bin/env bash
## @file build_docs.sh
## @brief Сборка HTML и PDF документации Doxygen с переносом готового PDF.
rm -rf docs/doxygen
doxygen Doxyfile > response.txt 2>&1
if [ -d "docs/doxygen/latex" ]; then
  make -C docs/doxygen/latex pdf >> response.txt 2>&1 || true
  grep -n -C 1 "^! " docs/doxygen/latex/refman.log >> response.txt 2>&1 || true
  if [ -f "docs/doxygen/latex/refman.pdf" ]; then
    mv -f docs/doxygen/latex/refman.pdf docs/doxygen/setun_trv20_docs.pdf
    rm -rf docs/doxygen/latex
  fi
fi
ls -lh docs/doxygen/setun_trv20_docs.pdf docs/doxygen/html/index.html >> response.txt 2>&1
