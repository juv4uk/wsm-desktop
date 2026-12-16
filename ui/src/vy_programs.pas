{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Перелік програм, зібраних у систему (каркас vy_app). Нова програма це один
  рядок тут; меню запуску, вікно й усе інше вона отримує сама.
}
unit vy_programs;

{$mode objfpc}{$H+}

interface

procedure ProgramsRegister;

implementation

uses
  vy_lichylnyk, vy_desk_app;

procedure ProgramsRegister;
begin
  LichylnykRegister;
  { Системні дії живуть у глобальному каркасі так само, як звичайні програми.
    У хост-режимі вони видимі, але вимкнені з чесним поясненням. }
  DeskRegister(DeskHostCapability);
end;

end.
