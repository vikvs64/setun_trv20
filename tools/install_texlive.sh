#!/usr/bin/env bash
## @file install_texlive.sh
## @brief Установка минимального набора TeX Live для сборки PDF в Doxygen.

sudo apt-get update -qq
sudo apt-get install -y --no-install-recommends \
  texlive-latex-base \
  texlive-latex-extra \
  texlive-lang-cyrillic \
  texlive-fonts-recommended > response.txt 2>&1

if command -v pdflatex >/dev/null 2>&1; then
  echo "pdflatex: OK ($(command -v pdflatex))" >> response.txt
else
  echo "pdflatex: ОШИБКА УСТАНОВКИ" >> response.txt
fi
