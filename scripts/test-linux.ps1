# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Повний прогін тестів у Linux (WSL) на копії поточної гілки: тести написані під POSIX,
# на Windows їх частину свідомо пропущено. Потрібно один раз у WSL (Ubuntu 24.04, від root):
#   apt-get install -y make jq fpc python3-venv; useradd -m wsm;
#   su - wsm -c 'python3 -m venv ~/venv && ~/venv/bin/pip install "jsonschema[format]==4.26.0" pyyaml'
# Файлів репозиторію скрипт не міняє.
param([string]$Distro = 'Ubuntu-24.04')
$ErrorActionPreference = 'Stop'
$repo = (git rev-parse --show-toplevel).Trim()
$branch = (git rev-parse --abbrev-ref HEAD).Trim()
$wslRepo = (wsl.exe -d $Distro -- wslpath -a $repo.Replace('\', '/')).Trim()
$cmd = "git config --global --add safe.directory '*'; rm -rf ~/wsm-t; git clone -q '$wslRepo' ~/wsm-t; " +
       "cd ~/wsm-t; git checkout -q '$branch'; ~/venv/bin/python -m unittest discover -s tests -p 'test_*.py' 2>&1 | grep -aE '^(Ran |OK|FAILED|ERROR:|FAIL:)'"
wsl.exe -d $Distro -u wsm -- bash -lc $cmd
