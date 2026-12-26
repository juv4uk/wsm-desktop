{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Compile-only witness for the shared UI dependency graph.
  The pinned x86_64-embedded compiler must be able to compile the UI event
  core, event loop, replay path and installer without host-only JSON units.
}
program vy_kernel_dependency_compile;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  vy_core,
  vy_run,
  vy_replay,
  vy_install_app,
  vy_editor,
  kistochka_parser;   { редактор викликає парсер напряму - без процесу }

begin
end.
