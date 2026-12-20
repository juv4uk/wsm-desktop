{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Перел╕к програм, з╕браних у систему (каркас vy_app). Нова програма це один
  рядок тут; меню запуску, в╕кно й усе ╕нше вона отриму╓ сама.
}
unit vy_programs;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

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
