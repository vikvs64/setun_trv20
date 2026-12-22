#!/usr/bin/env bash
## @file fix_texlive.sh
## @brief Доустановка пакета texlive-plain-generic (listofitems.sty) и сборка документации.

sudo apt-get install -y --no-install-recommends texlive-plain-generic > /dev/null 2>&1
./tools/build_docs.sh
