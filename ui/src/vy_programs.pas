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
  vy_lichylnyk;

procedure ProgramsRegister;
begin
  LichylnykRegister;
end;

end.
