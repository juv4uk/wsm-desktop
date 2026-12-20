{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Compile-only witness for the shared UI dependency graph.
  The pinned x86_64-embedded compiler must be able to compile the UI event
  core, event loop, replay path and installer without host-only JSON units.
}
program vy_kernel_dependency_compile;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  vy_core,
  vy_run,
  vy_replay,
  vy_install_app,
  vy_editor,
  kistochka_parser;   { редактор виклика╓ парсер напряму - без процесу }

begin
end.
