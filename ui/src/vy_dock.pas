{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Виб╕р людини щодо дока: чи сто╖ть в╕н на м╕сц╕ й де живуть годинник та розкладка.
  Стор╕нка "Налаштування -> Док"; збер╕га╓ться разом з ╕ншими налаштуваннями.
}
unit vy_dock;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

const
  DockShowCount = 2;
  dockAlways = 0;     { док видно завжди }
  dockAuto = 1;       { сплива╓ б╕ля нижнього краю, Super закр╕плю╓ }

  DockInfoCount = 2;
  dockInfoDock = 0;   { годинник ╕ розкладка праворуч у доку, поки в╕н закр╕плений }
  dockInfoBar = 1;    { завжди в стр╕чц╕ меню }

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
