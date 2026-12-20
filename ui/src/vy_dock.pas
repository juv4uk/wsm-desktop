{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  ÷ибір людини щодо дока: чи стоїть він на місці й де живуть годинник та розкладка.
  Сторінка "Налаштування -> Док"; зберігається разом з іншими налаштуваннями.
}
unit vy_dock;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

interface

const
  DockShowCount = 2;
  dockAlways = 0;     { док видно завжди }
  dockAuto = 1;       { спливає біля нижнього краю, Super закріплює }

  DockInfoCount = 2;
  dockInfoDock = 0;   { годинник і розкладка праворуч у доку, поки він закріплений }
  dockInfoBar = 1;    { завжди в стрічці меню }

var
  DockShow: LongInt = dockAlways;
  DockInfo: LongInt = dockInfoDock;
  DockLayoutShow: Boolean = True;

procedure DockApply(Show, Info, Layout: LongInt);

implementation

procedure DockApply(Show, Info, Layout: LongInt);
begin
  if (Show >= 0) and (Show < DockShowCount) then
    DockShow := Show;
  if (Info >= 0) and (Info < DockInfoCount) then
    DockInfo := Info;
  DockLayoutShow := Layout <> 0;
end;

end.
