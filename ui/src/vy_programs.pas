{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Перелік програм, зібраних у систему (каркас vy_app). Нова програма це один
  рядок тут; меню запуску, вікно й усе інше вона отримує сама.
}
unit vy_programs;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

interface

procedure ProgramsRegister;

implementation

uses
  vy_lichylnyk, vy_desk_app, vy_diski, vy_services_app, vy_network_app;

procedure ProgramsRegister;
begin
  LichylnykRegister;
  DeskRegister(DeskHostCapability);
  DiskiRegister;
  ServicesRegister;
  NetworkRegister;
end;

end.
