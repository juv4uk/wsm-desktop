{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самоперев╕рка лог╕ки зоряного меню (vy_star).

  Модуль чистий: жодного малювання, файл╕в чи вводу-виводу. Перев╕ря╓мо саме
  те, на чому в╕н може тихо зламатися:

  - межа "мертво╖" зони центру (рад╕ус 12: р╕вно 12 це вже напрямок, 11 н╕);
  - пороги 22°, як╕ в╕др╕зняють горизонтальний ╕ вертикальний пром╕нь в╕д
    д╕агонального, з обох бок╕в порога;
  - в╕дсутн╕сть переповнення на великих зсувах (модуль раху╓ в Int64);
  - узгоджен╕сть StarDX/StarDY з╕ StarDirection (ус╕ в╕с╕м напрямк╕в ╕
    протилежн╕ ╖м);
  - порожн╕й ╕ хибний вх╕д: нев╕доме меню, ╕ндекс поза межами, напрямок,
    якого в меню нема╓;
  - ╕нвар╕анти меню: напрямки в межах 0..7 ╕ не повторюються, листок ма╓ д╕ю,
    п╕дменю не ма╓ д╕╖.

  Кожна перев╕рка ловить конкретну регрес╕ю: без виправлення вона червона,
  з виправленням зелена.

  Запуск: vy_star_selftest --selftest }

program vy_star_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_star, vy_galaxy;

var
  Checks: Integer = 0;
  Failures: Integer = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

function DirText(D: LongInt): string;
begin
  Result := #$CE#$C1#$D0#$D2#$D1#$CD#$CF#$CB'=' + IntToStr(D);
end;

function PointText(DX, DY, Got: LongInt): string;
begin
  Result := Format('(%d,%d) -> %d', [DX, DY, Got]);
end;

procedure CheckDir(const Name: string; DX, DY, Want: LongInt);
var
  Got: LongInt;
begin
  Got := StarDirection(DX, DY);
  Check(Name, Got = Want, PointText(DX, DY, Got) + ', '#$D4#$D2#$C5#$C2#$C1' ' + IntToStr(Want));
end;

{ Центр меню це "мертва" зона: у н╕й н╕чого не вибрано. Межа р╕вно 12. }
procedure TestDeadZone;
begin
  CheckDir(#$C3#$C5#$CE#$D4#$D2' '#$CE#$C5' '#$CD#$C1#$A4' '#$CE#$C1#$D0#$D2#$D1#$CD#$CB#$D5'', 0, 0, -1);
  CheckDir(#$C2#$CC#$C9#$DA#$D8#$CB#$C1' '#$D4#$CF#$DE#$CB#$C1' '#$D7#$D3#$C5#$D2#$C5#$C4#$C9#$CE#$A6' '#$CD#$C5#$D2#$D4#$D7#$CF#$A7' '#$DA#$CF#$CE#$C9'', 5, 5, -1);
  CheckDir(#$CF#$D3#$D4#$C1#$CE#$CE#$D1' '#$D4#$CF#$DE#$CB#$C1' '#$CD#$C5#$D2#$D4#$D7#$CF#$A7' '#$DA#$CF#$CE#$C9' '#$D0#$CF' '#$CF#$D3#$A6' X', 11, 0, -1);
  CheckDir(#$CF#$D3#$D4#$C1#$CE#$CE#$D1' '#$D4#$CF#$DE#$CB#$C1' '#$CD#$C5#$D2#$D4#$D7#$CF#$A7' '#$DA#$CF#$CE#$C9' '#$D0#$CF' '#$CF#$D3#$A6' Y', 0, -11, -1);
  CheckDir(#$CF#$D3#$D4#$C1#$CE#$CE#$D1' '#$D4#$CF#$DE#$CB#$C1' '#$CD#$C5#$D2#$D4#$D7#$CF#$A7' '#$DA#$CF#$CE#$C9' '#$D0#$CF' '#$C4#$A6#$C1#$C7#$CF#$CE#$C1#$CC#$A6'', 8, 8, -1);
  CheckDir(#$D2#$A6#$D7#$CE#$CF' '#$D2#$C1#$C4#$A6#$D5#$D3' '#$D5#$D6#$C5' '#$C4#$C1#$A4' '#$CE#$C1#$D0#$D2#$D1#$CD#$CF#$CB' ('#$D3#$C8#$A6#$C4')', 12, 0, 0);
  CheckDir(#$D0#$D2#$D1#$CD#$CF' '#$D7#$CE#$C9#$DA' '#$D7#$D5#$D3#$C1' '#$CE#$C5#$CD#$C1#$A4'', 0, 12, -1);
  CheckDir(#$D0#$D2#$D1#$CD#$CF' '#$D7#$C7#$CF#$D2#$D5' '#$D7#$D5#$D3#$C1' '#$CE#$C5#$CD#$C1#$A4'', 0, -12, -1);
  CheckDir(#$D2#$A6#$D7#$CE#$CF' '#$D2#$C1#$C4#$A6#$D5#$D3' '#$D5#$D6#$C5' '#$C4#$C1#$A4' '#$CE#$C1#$D0#$D2#$D1#$CD#$CF#$CB' ('#$DA#$C1#$C8#$A6#$C4')', -12, 0, 4);
end;

{ Середн╕ вуса й пороги: пологий рух це середн╕й вус, крутий це вже н╕чий. }
procedure TestCardinalAndThresholds;
begin
  CheckDir(#$D3#$C8#$A6#$C4'', 100, 0, 0);
  CheckDir(#$DA#$C1#$C8#$A6#$C4'', -100, 0, 4);
  CheckDir(#$D0#$D2#$D1#$CD#$CF' '#$D7#$C7#$CF#$D2#$D5' '#$CE#$A6#$DE#$CF#$C7#$CF'', 0, -100, -1);
  CheckDir(#$D0#$D2#$D1#$CD#$CF' '#$D7#$CE#$C9#$DA' '#$CE#$A6#$DE#$CF#$C7#$CF'', 0, 100, -1);

  { AY*4 < AX: середн╕й вус. }
  CheckDir(#$D3#$C5#$D2#$C5#$C4#$CE#$A6#$CA' '#$D0#$D2#$C1#$D7#$C9#$CA' '#$D5' '#$CD#$C5#$D6#$C1#$C8' '#$D0#$CF#$D2#$CF#$C7#$C1'', 100, 24, 0);
  CheckDir(#$CE#$C1' '#$D0#$CF#$D2#$CF#$DA#$A6' '#$D7#$D6#$C5' '#$CE#$C9#$D6#$CE#$A6#$CA' '#$D0#$D2#$C1#$D7#$C9#$CA'', 100, 25, 7);
  CheckDir(#$D3#$C5#$D2#$C5#$C4#$CE#$A6#$CA' '#$CC#$A6#$D7#$C9#$CA' '#$D5' '#$CD#$C5#$D6#$C1#$C8' '#$D0#$CF#$D2#$CF#$C7#$C1'', -100, 24, 4);
  CheckDir(#$DA#$C1' '#$D0#$CF#$D2#$CF#$C7#$CF#$CD' '#$CE#$C9#$D6#$CE#$A6#$CA' '#$CC#$A6#$D7#$C9#$CA'', -100, 26, 5);

  { AY > AX*2: м╕ж вусами порожньо. }
  CheckDir(#$CB#$D2#$D5#$D4#$C9#$CA' '#$D5#$CE#$C9#$DA' '#$DD#$C5' '#$D7#$D5#$D3'', 50, 100, 7);
  CheckDir(#$CB#$D2#$D5#$D4#$A6#$DB#$C9#$CA' '#$DA#$C1' '#$D0#$CF#$D2#$A6#$C7' '#$D5#$D6#$C5' '#$CE#$A6#$DE#$C9#$CA'', 49, 100, -1);
  CheckDir(#$CB#$D2#$D5#$D4#$C9#$CA' '#$D5#$C7#$CF#$D2#$D5' '#$DD#$C5' '#$D7#$D5#$D3'', -50, -100, 3);
  CheckDir(#$CB#$D2#$D5#$D4#$A6#$DB#$C9#$CA' '#$D5#$C7#$CF#$D2#$D5' '#$CE#$A6#$DE#$C9#$CA'', -49, -100, -1);
end;

procedure TestDiagonals;
begin
  CheckDir(#$D0#$A6#$D7#$CE#$A6#$DE#$CE#$C9#$CA' '#$D3#$C8#$A6#$C4'', 100, -100, 1);
  CheckDir(#$D0#$A6#$D7#$CE#$A6#$DE#$CE#$C9#$CA' '#$DA#$C1#$C8#$A6#$C4'', -100, -100, 3);
  CheckDir(#$D0#$A6#$D7#$C4#$C5#$CE#$CE#$C9#$CA' '#$DA#$C1#$C8#$A6#$C4'', -100, 100, 5);
  CheckDir(#$D0#$A6#$D7#$C4#$C5#$CE#$CE#$C9#$CA' '#$D3#$C8#$A6#$C4'', 100, 100, 7);
  CheckDir(#$D2#$A6#$D7#$CE#$C1' '#$C4#$A6#$C1#$C7#$CF#$CE#$C1#$CC#$D8' '#$CE#$C1' '#$CD#$C5#$D6#$A6' '#$CD#$C5#$D2#$D4#$D7#$CF#$A7' '#$DA#$CF#$CE#$C9'', 12, -12, 1);
  CheckDir(#$CC#$C5#$C4#$D8' '#$D0#$CF#$CD#$A6#$D4#$CE#$C9#$CA' '#$D0#$C5#$D2#$C5#$CB#$A6#$D3' '#$D5' '#$C2#$A6#$CB' '#$D3#$C8#$CF#$C4#$D5'', 13, -12, 1);
end;

{ Кожен к╕нець вуса ма╓ вибирати саме св╕й вус: ╕накше рух уздовж вуса хибив би. }
procedure TestDirectionTableAgrees;
var
  D, Got: LongInt;
begin
  for D := 0 to StarDirCount - 1 do
  begin
    if (D = 2) or (D = 6) then
    begin
      Check(#$D7#$C7#$CF#$D2#$D5' '#$CA' '#$D5#$CE#$C9#$DA' '#$D7#$D5#$D3#$A6#$D7' '#$CE#$C5#$CD#$C1#$A4', '#$CE#$C1#$D0#$D2#$D1#$CD#$CF#$CB' ' + IntToStr(D),
        (StarTipDX[D] = 0) and (StarTipDY[D] = 0));
      Continue;
    end;
    Got := StarDirection(StarTipDX[D], StarTipDY[D]);
    Check(#$CB#$A6#$CE#$C5#$C3#$D8' '#$D7#$D5#$D3#$C1' '#$D7#$C9#$C2#$C9#$D2#$C1#$A4' '#$D3#$D7#$A6#$CA' '#$D7#$D5#$D3', '#$CE#$C1#$D0#$D2#$D1#$CD#$CF#$CB' ' + IntToStr(D), Got = D, DirText(Got));
    Check(#$D7#$D5#$D3' '#$A6#$DA' '#$D0#$A6#$C4#$CD#$C5#$CE#$C0' '#$D2#$CF#$DA#$CB#$D2#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1' '#$C2#$A6#$CC#$D1' '#$CB#$A6#$CE#$C3#$D1', '#$CE#$C1#$D0#$D2#$D1#$CD#$CF#$CB' ' + IntToStr(D),
      Abs(StarTipDX[D]) >= StarReach);
  end;
end;

{ Модуль раху╓ в Int64: велик╕ зсуви не мають переповнювати пор╕вняння. }
procedure TestLargeOffsets;
begin
  CheckDir(#$D7#$C5#$CC#$C9#$CB#$C9#$CA' '#$DA#$D3#$D5#$D7' '#$D0#$CF' '#$C4#$A6#$C1#$C7#$CF#$CE#$C1#$CC#$A6'', 2000000000, 2000000000, 7);
  CheckDir(#$D7#$C5#$CC#$C9#$CB#$C9#$CA' '#$DA#$D3#$D5#$D7' '#$CE#$C1' '#$DA#$C1#$C8#$A6#$C4'', -2000000000, 0, 4);
  CheckDir(#$D7#$C5#$CC#$C9#$CB#$C9#$CA' '#$DA#$D3#$D5#$D7' '#$D5#$DA#$C4#$CF#$D7#$D6' '#$CF#$D3#$A6' X '#$DA' '#$CD#$C1#$CC#$C9#$CD' Y', 2000000000, 1, 0);
  CheckDir(#$D7#$C5#$CC#$C9#$CB#$C9#$CA' '#$DA#$D3#$D5#$D7' '#$D0#$D2#$D1#$CD#$CF' '#$D7#$C7#$CF#$D2#$D5' '#$CE#$A6#$DE#$C9#$CA'', 0, -2000000000, -1);
end;

procedure TestItemCount;
begin
  Check(#$CB#$CF#$D2#$C5#$CE#$C5#$D7#$C5' '#$CD#$C5#$CE#$C0' '#$CD#$C1#$A4' 4 '#$D0#$D2#$CF#$CD#$C5#$CE#$A6'', StarItemCount(stMenuRoot) = 4,
    IntToStr(StarItemCount(stMenuRoot)));
  Check(#$CD#$C5#$CE#$C0' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2#$D5' '#$CD#$C1#$A4' '#$D3#$D4#$A6#$CC#$D8#$CB#$C9' '#$D0#$D2#$CF#$CD#$C5#$CE#$A6#$D7', '#$D3#$CB#$A6#$CC#$D8#$CB#$C9' '#$D2#$A6#$D7#$CE#$A6#$D7'',
    StarItemCount(stMenuZoom) = StarZoomCount,
    IntToStr(StarItemCount(stMenuZoom)));
  Check(#$CD#$C5#$CE#$C0' "'#$F0#$C5#$D2#$C5#$CA#$D4#$C9' '#$C4#$CF'" '#$CD#$C1#$A4' '#$D3#$D4#$A6#$CC#$D8#$CB#$C9' '#$D0#$D2#$CF#$CD#$C5#$CE#$A6#$D7', '#$D3#$CB#$A6#$CC#$D8#$CB#$C9' '#$D4#$CF#$DE#$CF#$CB'',
    StarItemCount(stMenuGo) = GoCount, IntToStr(StarItemCount(stMenuGo)));
  Check(#$CD#$C5#$CE#$C0' '#$CE#$C5' '#$C2#$A6#$CC#$D8#$DB#$C5' '#$DA#$C1' '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$CE#$C1#$D0#$D2#$D1#$CD#$CB#$A6#$D7'',
    StarItemCount(stMenuRoot) <= StarDirCount);
  Check(#$CB#$CF#$D2#$C5#$CE#$C5#$D7#$C5' '#$CD#$C5#$CE#$C0' '#$D7#$CB#$CC#$C1#$C4#$C1#$A4#$D4#$D8#$D3#$D1' '#$D7' '#$CC#$A6#$CD#$A6#$D4' '#$DB#$C5#$D3#$D4#$C9' '#$D7#$D5#$D3#$A6#$D7'',
    StarItemCount(stMenuRoot) <= StarAppMax);
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C5' '#$CD#$C5#$CE#$C0' -1 '#$D0#$CF#$D2#$CF#$D6#$CE#$A4'', StarItemCount(-1) = 0,
    IntToStr(StarItemCount(-1)));
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C5' '#$CD#$C5#$CE#$C0' 99 '#$D0#$CF#$D2#$CF#$D6#$CE#$A4'', StarItemCount(99) = 0,
    IntToStr(StarItemCount(99)));
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C5' '#$CD#$C5#$CE#$C0' '#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' '#$D7#$A6#$C4#$CF#$CD#$C9#$C8' '#$D0#$CF#$D2#$CF#$D6#$CE#$A4'',
    StarItemCount(StarMenuCount) = 0, IntToStr(StarItemCount(StarMenuCount)));
end;

procedure TestRootMenu;
var
  It: TStarItem;
begin
  It := StarItem(stMenuRoot, 0);
  Check(#$CB#$CF#$D2#$A6#$CE#$D8': "'#$ED#$C1#$D3#$DB#$D4#$C1#$C2'" '#$D0#$D2#$C1#$D7#$CF#$D2#$D5#$DE' '#$D5#$C7#$CF#$D2#$A6' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$D0#$A6#$C4#$CD#$C5#$CE#$C0'',
    (It.Dir = 1) and (It.Sub = stMenuZoom) and (It.Act = saNone),
    DirText(It.Dir) + ' sub=' + IntToStr(It.Sub));
  Check(#$CB#$CF#$D2#$A6#$CE#$D8': "'#$ED#$C1#$D3#$DB#$D4#$C1#$C2'" '#$CD#$C1#$A4' '#$D0#$A6#$C4#$D0#$C9#$D3'', It.Text = #$ED#$C1#$D3#$DB#$D4#$C1#$C2'', It.Text);

  It := StarItem(stMenuRoot, 1);
  Check(#$CB#$CF#$D2#$A6#$CE#$D8': "'#$F0#$C5#$D2#$C5#$CA#$D4#$C9' '#$C4#$CF'" '#$CE#$C1' '#$D3#$C8#$CF#$C4#$A6' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$D0#$A6#$C4#$CD#$C5#$CE#$C0'',
    (It.Dir = 0) and (It.Sub = stMenuGo) and (It.Act = saNone),
    DirText(It.Dir) + ' sub=' + IntToStr(It.Sub));

  It := StarItem(stMenuRoot, 2);
  Check(#$CB#$CF#$D2#$A6#$CE#$D8': "'#$EE#$C1' '#$CD#$A6#$D3#$C3#$C5'" '#$D0#$D2#$C1#$D7#$CF#$D2#$D5#$DE' '#$D5#$CE#$C9#$DA#$D5' '#$C3#$C5' '#$C4#$A6#$D1', '#$CE#$C5' '#$D0#$A6#$C4#$CD#$C5#$CE#$C0'',
    (It.Dir = 7) and (It.Sub = -1) and (It.Act = saHome),
    DirText(It.Dir) + ' act=' + IntToStr(It.Act));

  It := StarItem(stMenuRoot, 3);
  Check(#$CB#$CF#$D2#$A6#$CE#$D8': "'#$E6#$CF#$CE' '#$A6' '#$D7#$C9#$C7#$CC#$D1#$C4'" '#$CE#$C1' '#$DA#$C1#$C8#$CF#$C4#$A6' '#$C3#$C5' '#$C4#$A6#$D1', '#$CE#$C5' '#$D0#$A6#$C4#$CD#$C5#$CE#$C0'',
    (It.Dir = 4) and (It.Sub = -1) and (It.Act = saDesk),
    DirText(It.Dir) + ' act=' + IntToStr(It.Act));

  Check(#$CF#$DE#$A6': '#$CC#$A6#$D7#$C5' '#$CA' '#$D0#$D2#$C1#$D7#$C5' '#$CE#$C1#$C4' '#$CE#$CF#$D3#$C9#$CB#$CF#$CD', '#$CD#$A6#$D6' '#$CE#$C9#$CD#$C9' '#$CA' '#$CE#$C9#$D6#$DE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF'',
    (StarEye(-StarEyeDX, StarEyeDY) = seLeft) and (StarEye(StarEyeDX, StarEyeDY) = seRight) and
    (StarEye(0, StarEyeDY) = 0) and (StarEye(0, 0) = 0) and (StarEye(StarTipDX[1], StarTipDY[1]) = 0),
    'StarEye');
end;

procedure TestZoomMenu;
var
  K: LongInt;
  It: TStarItem;
begin
  for K := 0 to StarZoomCount - 1 do
  begin
    It := StarItem(stMenuZoom, K);
    Check(#$CD#$C1#$D3#$DB#$D4#$C1#$C2': '#$D0#$D5#$CE#$CB#$D4' ' + IntToStr(K) + ' '#$C3#$C5' '#$C4#$A6#$D1' '#$D2#$A6#$D7#$CE#$D1'',
      (It.Act = saZoom + K) and (It.Sub = -1),
      'act=' + IntToStr(It.Act) + ' sub=' + IntToStr(It.Sub));
    Check(#$CD#$C1#$D3#$DB#$D4#$C1#$C2': '#$D0#$D5#$CE#$CB#$D4' ' + IntToStr(K) + ' '#$CD#$C1#$A4' '#$D0#$A6#$C4#$D0#$C9#$D3' '#$D2#$A6#$D7#$CE#$D1'',
      It.Text = StarZoomName[K], It.Text);
  end;
  Check(#$CD#$C1#$D3#$DB#$D4#$C1#$C2': '#$CE#$C1#$CA#$C2#$CC#$C9#$D6#$DE#$C9#$CA' '#$D2#$A6#$D7#$C5#$CE#$D8' '#$CC#$A6#$D7#$CF#$D2#$D5#$DE' '#$D5#$C7#$CF#$D2#$A6'',
    StarItem(stMenuZoom, 0).Dir = 3, DirText(StarItem(stMenuZoom, 0).Dir));
  Check(#$CD#$C1#$D3#$DB#$D4#$C1#$C2': '#$CE#$C1#$CA#$C4#$C1#$CC#$D8#$DB#$C9#$CA' '#$D2#$A6#$D7#$C5#$CE#$D8' '#$D0#$D2#$C1#$D7#$CF#$D2#$D5#$DE'',
    StarItem(stMenuZoom, StarZoomCount - 1).Dir = 0,
    DirText(StarItem(stMenuZoom, StarZoomCount - 1).Dir));
end;

procedure TestGoMenu;
var
  K: LongInt;
  It: TStarItem;
begin
  for K := 0 to GoCount - 1 do
  begin
    It := StarItem(stMenuGo, K);
    Check(#$D0#$C5#$D2#$C5#$C8#$A6#$C4': '#$D0#$D5#$CE#$CB#$D4' ' + IntToStr(K) + ' '#$C3#$C5' '#$C4#$A6#$D1' '#$D4#$CF#$DE#$CB#$C9'',
      (It.Act = saGo + K) and (It.Sub = -1),
      'act=' + IntToStr(It.Act) + ' sub=' + IntToStr(It.Sub));
    Check(#$D0#$C5#$D2#$C5#$C8#$A6#$C4': '#$D0#$D5#$CE#$CB#$D4' ' + IntToStr(K) + ' '#$CD#$C1#$A4' '#$D0#$A6#$C4#$D0#$C9#$D3' '#$D4#$CF#$DE#$CB#$C9'',
      It.Text = GoNames[K], It.Text);
  end;
  Check(#$D0#$C5#$D2#$C5#$C8#$A6#$C4': '#$D4#$CF#$DE#$CB#$C1' 0 '#$CE#$C1' '#$D0#$A6#$D7#$CE#$CF#$DE#$A6'',
    StarItem(stMenuGo, 0).Dir = 1, DirText(StarItem(stMenuGo, 0).Dir));
  Check(#$D0#$C5#$D2#$C5#$C8#$A6#$C4': '#$CF#$D3#$D4#$C1#$CE#$CE#$D1' '#$D4#$CF#$DE#$CB#$C1' '#$CE#$C1' '#$D0#$A6#$D7#$C4#$C5#$CE#$CE#$CF#$CD#$D5' '#$D3#$C8#$CF#$C4#$A6'',
    StarItem(stMenuGo, GoCount - 1).Dir = 7,
    DirText(StarItem(stMenuGo, GoCount - 1).Dir));
end;

{ Хибний ╕ндекс не ма╓ вигадувати пункт: порожн╕й п╕дпис, жодно╖ д╕╖,
  жодного п╕дменю. }
procedure TestItemOutOfRange;
var
  It: TStarItem;

  procedure ExpectEmpty(const What: string; Menu, K: LongInt);
  begin
    It := StarItem(Menu, K);
    Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D0#$D5#$CE#$CB#$D4': ' + What,
      (It.Text = '') and (It.Act = saNone) and (It.Sub = -1),
      'text="' + It.Text + '" act=' + IntToStr(It.Act) + ' sub=' + IntToStr(It.Sub));
  end;

begin
  ExpectEmpty(#$CB#$CF#$D2#$A6#$CE#$D8', '#$A6#$CE#$C4#$C5#$CB#$D3' -1', stMenuRoot, -1);
  ExpectEmpty(#$CB#$CF#$D2#$A6#$CE#$D8', '#$A6#$CE#$C4#$C5#$CB#$D3' 5 ('#$DA#$C1' '#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CD')', stMenuRoot, 5);
  ExpectEmpty(#$CD#$C1#$D3#$DB#$D4#$C1#$C2', '#$A6#$CE#$C4#$C5#$CB#$D3' '#$DA#$C1' '#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CD'', stMenuZoom, StarZoomCount);
  ExpectEmpty(#$D0#$C5#$D2#$C5#$C8#$A6#$C4', '#$A6#$CE#$C4#$C5#$CB#$D3' '#$DA#$C1' '#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CD'', stMenuGo, GoCount);
  ExpectEmpty(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C5' '#$CD#$C5#$CE#$C0', '#$A6#$CE#$C4#$C5#$CB#$D3' 0', 99, 0);
  ExpectEmpty(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C5' '#$CD#$C5#$CE#$C0', '#$A6#$CE#$C4#$C5#$CB#$D3' -7', -7, -7);
end;

{ Пошук променя за напрямком: кожен наявний пункт знаходиться за власним
  напрямком, а в╕льний напрямок да╓ -1. }
procedure TestFind;
var
  Menu, K, Dir, Back: LongInt;
begin
  for Menu := 0 to StarMenuCount - 1 do
    for K := 0 to StarItemCount(Menu) - 1 do
    begin
      Dir := StarItem(Menu, K).Dir;
      Back := StarFind(Menu, Dir);
      Check(Format(#$D0#$CF#$DB#$D5#$CB': '#$CD#$C5#$CE#$C0' %d, '#$D0#$D5#$CE#$CB#$D4' %d '#$DA#$C1' '#$CE#$C1#$D0#$D2#$D1#$CD#$CB#$CF#$CD' %d', [Menu, K, Dir]),
        Back = K, #$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF' ' + IntToStr(Back));
    end;

  Check(#$D0#$CF#$DB#$D5#$CB': '#$CC#$A6#$D7#$C9#$CA' '#$CE#$C9#$D6#$CE#$A6#$CA' '#$D7#$D5#$D3' '#$D5' '#$CB#$CF#$D2#$C5#$CE#$A6' '#$D7#$A6#$CC#$D8#$CE#$C9#$CA'',
    StarFind(stMenuRoot, 5) = -1, IntToStr(StarFind(stMenuRoot, 5)));
  Check(#$D0#$CF#$DB#$D5#$CB': '#$CE#$C1#$D0#$D2#$D1#$CD#$CF#$CB' -1 '#$CE#$C5' '#$DA#$CE#$C1#$C8#$CF#$C4#$C9#$D4#$D8#$D3#$D1'',
    StarFind(stMenuRoot, -1) = -1, IntToStr(StarFind(stMenuRoot, -1)));
  Check(#$D0#$CF#$DB#$D5#$CB': '#$CE#$C1#$D0#$D2#$D1#$CD#$CF#$CB' 8 '#$CE#$C5' '#$DA#$CE#$C1#$C8#$CF#$C4#$C9#$D4#$D8#$D3#$D1'',
    StarFind(stMenuRoot, 8) = -1, IntToStr(StarFind(stMenuRoot, 8)));
  Check(#$D0#$CF#$DB#$D5#$CB': '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C5' '#$CD#$C5#$CE#$C0' '#$CE#$C5' '#$DA#$CE#$C1#$C8#$CF#$C4#$C9#$D4#$D8' '#$CE#$A6#$DE#$CF#$C7#$CF'',
    StarFind(99, 0) = -1, IntToStr(StarFind(99, 0)));
end;

{ ╤нвар╕анти, сп╕льн╕ для вс╕х меню: напрямки в межах 0..7, не повторюються;
  листок ма╓ д╕ю, п╕дменю д╕╖ не ма╓; п╕дменю ╕сну╓. }
procedure TestMenuInvariants;
var
  Menu, K, J, Dir: LongInt;
  It, Other: TStarItem;
  Seen: array[0..StarDirCount - 1] of Boolean;
  Dup: Boolean;
begin
  for Menu := 0 to StarMenuCount - 1 do
  begin
    for Dir := 0 to StarDirCount - 1 do
      Seen[Dir] := False;
    Dup := False;
    for K := 0 to StarItemCount(Menu) - 1 do
    begin
      It := StarItem(Menu, K);
      Check(Format(#$CD#$C5#$CE#$C0' %d, '#$D0#$D5#$CE#$CB#$D4' %d: '#$CE#$C1#$D0#$D2#$D1#$CD#$CF#$CB' '#$D5' '#$CD#$C5#$D6#$C1#$C8' 0..7', [Menu, K]),
        (It.Dir >= 0) and (It.Dir < StarDirCount), DirText(It.Dir));
      if (It.Dir >= 0) and (It.Dir < StarDirCount) then
      begin
        if Seen[It.Dir] then
          Dup := True;
        Seen[It.Dir] := True;
      end;
      Check(Format(#$CD#$C5#$CE#$C0' %d, '#$D0#$D5#$CE#$CB#$D4' %d: '#$CC#$C9#$D3#$D4#$CF#$CB' '#$CD#$C1#$A4' '#$C4#$A6#$C0', '#$D0#$A6#$C4#$CD#$C5#$CE#$C0' '#$CE#$C5' '#$CD#$C1#$A4'', [Menu, K]),
        ((It.Sub >= 0) and (It.Act = saNone)) or
        ((It.Sub < 0) and (It.Act <> saNone)),
        'act=' + IntToStr(It.Act) + ' sub=' + IntToStr(It.Sub));
      if It.Sub >= 0 then
        Check(Format(#$CD#$C5#$CE#$C0' %d, '#$D0#$D5#$CE#$CB#$D4' %d: '#$D0#$A6#$C4#$CD#$C5#$CE#$C0' '#$A6#$D3#$CE#$D5#$A4'', [Menu, K]),
          (It.Sub >= 0) and (It.Sub < StarMenuCount) and
          (StarItemCount(It.Sub) > 0), IntToStr(It.Sub));
      Check(Format(#$CD#$C5#$CE#$C0' %d, '#$D0#$D5#$CE#$CB#$D4' %d: '#$D0#$A6#$C4#$D0#$C9#$D3' '#$CE#$C5#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA'', [Menu, K]),
        It.Text <> '', 'text="' + It.Text + '"');
      { Пункт не ма╓ зб╕гатися з ╕ншим пунктом того самого меню. }
      for J := K + 1 to StarItemCount(Menu) - 1 do
      begin
        Other := StarItem(Menu, J);
        if (Other.Dir = It.Dir) or (Other.Text = It.Text) then
          Dup := True;
      end;
    end;
    Check(Format(#$CD#$C5#$CE#$C0' %d: '#$D0#$D5#$CE#$CB#$D4#$C9' '#$D2#$A6#$DA#$CE#$A6' ('#$CE#$C1#$D0#$D2#$D1#$CD#$CF#$CB' '#$A6' '#$D0#$A6#$C4#$D0#$C9#$D3')', [Menu]), not Dup);
  end;
end;

{ Р╕вн╕ масштабу зростають ╕ лежать у межах галактики. }
procedure TestZoomLevels;
var
  K: LongInt;
  Growing, InRange: Boolean;
begin
  Growing := True;
  InRange := True;
  for K := 0 to StarZoomCount - 1 do
  begin
    if StarZoomLevel[K] < 0 then
      InRange := False;
    if StarZoomLevel[K] > ZoomMax then
      InRange := False;
    if K > 0 then
      if StarZoomLevel[K] <= StarZoomLevel[K - 1] then
        Growing := False;
  end;
  Check(#$D2#$A6#$D7#$CE#$A6' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2#$D5' '#$DA#$D2#$CF#$D3#$D4#$C1#$C0#$D4#$D8'', Growing);
  Check(#$D2#$A6#$D7#$CE#$A6' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2#$D5' '#$D7' '#$CD#$C5#$D6#$C1#$C8' 0..ZoomMax', InRange);
  Check(#$CE#$C1#$CA#$C2#$CC#$C9#$D6#$DE#$C9#$CA' '#$D2#$A6#$D7#$C5#$CE#$D8' '#$C3#$C5' 1:1', StarZoomLevel[0] = 0,
    IntToStr(StarZoomLevel[0]));
  Check(#$CE#$C1#$CA#$C4#$C1#$CC#$D8#$DB#$C9#$CA' '#$D2#$A6#$D7#$C5#$CE#$D8' '#$C3#$C5' '#$D7#$D3#$D1' '#$C7#$C1#$CC#$C1#$CB#$D4#$C9#$CB#$C1'',
    StarZoomLevel[StarZoomCount - 1] = ZoomMax,
    IntToStr(StarZoomLevel[StarZoomCount - 1]));
end;


procedure TestAppMenu;
var
  K: LongInt;
  It: TStarItem;
  Dirs: array[0..5] of LongInt;
  Dup: Boolean;
  I, J: LongInt;
begin
  StarAppClear;
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A4' '#$CD#$C5#$CE#$C0' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD'', StarItemCount(stMenuApp) = 0,
    IntToStr(StarItemCount(stMenuApp)));

  StarAppAdd(#$F4#$C5#$D2#$CD#$A6#$CE#$C1#$CC'', 101);
  StarAppAdd(#$F3#$D4#$CF#$CC'', 102);
  Check(#$C4#$CF#$C4#$C1#$CE#$CF' '#$C4#$D7#$A6' '#$C4#$A6#$A7'', StarItemCount(stMenuApp) = 2,
    IntToStr(StarItemCount(stMenuApp)));

  It := StarItem(stMenuApp, 0);
  Check(#$D4#$C5#$CB#$D3#$D4' '#$D0#$C5#$D2#$DB#$CF#$A7' '#$C4#$A6#$A7'', It.Text = #$F4#$C5#$D2#$CD#$A6#$CE#$C1#$CC'', It.Text);
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$D0#$C5#$D2#$DB#$CF#$A7' '#$C4#$A6#$A7'', It.Act = 101, IntToStr(It.Act));
  Check(#$D0#$A6#$C4#$CD#$C5#$CE#$C0' '#$CE#$C5#$CD#$C1#$A4'', It.Sub = -1, IntToStr(It.Sub));

  { Кожна д╕я с╕да╓ на СВ╤Й вус: ╕накше два пункти накладуться ╕
    один стане недосяжним. }
  Dup := False;
  for K := 0 to StarItemCount(stMenuApp) - 1 do
    Dirs[K] := StarItem(stMenuApp, K).Dir;
  for I := 0 to StarItemCount(stMenuApp) - 1 do
    for J := I + 1 to StarItemCount(stMenuApp) - 1 do
      if Dirs[I] = Dirs[J] then
        Dup := True;
  Check(#$CE#$C1#$D0#$D2#$D1#$CD#$CB#$C9' '#$D2#$A6#$DA#$CE#$A6'', not Dup);

  { Шостий вус - межа носика. }
  StarAppClear;
  for K := 0 to StarAppMax + 2 do
    StarAppAdd(#$E4#$A6#$D1' ' + IntToStr(K), 200 + K);
  Check(#$C2#$A6#$CC#$D8#$DB#$C5' '#$DB#$C5#$D3#$D4#$C9' '#$CE#$C5' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', StarItemCount(stMenuApp) = StarAppMax,
    IntToStr(StarItemCount(stMenuApp)));

  StarAppClear;
  Check(#$CF#$DE#$C9#$DD#$C5#$CE#$CE#$D1' '#$D3#$CB#$C9#$C4#$C1#$A4' '#$CD#$C5#$CE#$C0'', StarItemCount(stMenuApp) = 0,
    IntToStr(StarItemCount(stMenuApp)));
end;

procedure TestAppFind;
var
  K, Idx: LongInt;
  Ok: Boolean;
begin
  { StarFind за напрямком мусить повертати р╕вно той ╕ндекс, чий це
    вус. ╤накше натиск на вус в╕дкри╓ не ту д╕ю. }
  StarAppClear;
  StarAppAdd(#$F0#$C5#$D2#$DB#$C1'', 11);
  StarAppAdd(#$E4#$D2#$D5#$C7#$C1'', 12);
  StarAppAdd(#$F4#$D2#$C5#$D4#$D1'', 13);

  Ok := True;
  for K := 0 to StarItemCount(stMenuApp) - 1 do
  begin
    Idx := StarFind(stMenuApp, StarItem(stMenuApp, K).Dir);
    if Idx <> K then
      Ok := False;
  end;
  Check(#$CB#$CF#$D6#$C5#$CE' '#$D7#$D5#$D3' '#$DA#$CE#$C1#$C8#$CF#$C4#$C9#$D4#$D8' '#$D3#$D7#$A6#$CA' '#$D0#$D5#$CE#$CB#$D4'', Ok);

  { Напрямок, якого в меню нема╓, не ма╓ вказувати на чужий пункт. }
  Check(#$D7#$A6#$CC#$D8#$CE#$C9#$CA' '#$D7#$D5#$D3' '#$CE#$C5' '#$DA#$CE#$C1#$C8#$CF#$C4#$C9#$D4#$D8#$D3#$D1'',
    StarFind(stMenuApp, 2) = -1, IntToStr(StarFind(stMenuApp, 2)));

  { Порожн╓ меню: жоден напрямок не знаходиться. }
  StarAppClear;
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A4' '#$CD#$C5#$CE#$C0' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$DA#$CE#$C1#$C8#$CF#$C4#$C9#$D4#$D8'',
    StarFind(stMenuApp, 1) = -1, IntToStr(StarFind(stMenuApp, 1)));
end;

procedure TestItemBounds;
var
  Menus: array[0..3] of LongInt;
  M, K, N: LongInt;
  It: TStarItem;
  Ok: Boolean;
begin
  { StarItem мусить бути безпечним за будь-якого ╕ндексу: повертати
    порожн╕й пункт, а не читати поза масивом ╕ не в╕ддавати половину
    сус╕днього. Обходимо кожне меню з обох бок╕в. }
  Menus[0] := stMenuRoot;
  Menus[1] := stMenuZoom;
  Menus[2] := stMenuGo;
  Menus[3] := stMenuApp;

  StarAppClear;
  StarAppAdd(#$B4#$C4#$C9#$CE#$C1'', 1);

  Ok := True;
  for M := 0 to High(Menus) do
  begin
    N := StarItemCount(Menus[M]);
    for K := -3 to N + 3 do
      if (K < 0) or (K >= N) then
      begin
        It := StarItem(Menus[M], K);
        if (It.Text <> '') or (It.Sub <> -1) or (It.Dir <> 0) then
          Ok := False;
      end;
  end;
  Check(#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' - '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D0#$D5#$CE#$CB#$D4' '#$D5' '#$CB#$CF#$D6#$CE#$CF#$CD#$D5' '#$CD#$C5#$CE#$C0'', Ok);

  { Нев╕доме меню теж не ма╓ н╕чого вигадувати. }
  It := StarItem(99, 0);
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C5' '#$CD#$C5#$CE#$C0' '#$C4#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D0#$D5#$CE#$CB#$D4'',
    (It.Text = '') and (It.Sub = -1) and (It.Dir = 0));

  { А в межах - заповнений. }
  It := StarItem(stMenuRoot, 0);
  Check(#$D5' '#$CD#$C5#$D6#$C1#$C8' '#$D0#$D5#$CE#$CB#$D4' '#$DA#$C1#$D0#$CF#$D7#$CE#$C5#$CE#$C9#$CA'', It.Text <> '', It.Text);

  StarAppClear;
end;

procedure TestZoomAndGoContents;
var
  K, N: LongInt;
  It: TStarItem;
  Ok: Boolean;
  Dirs: array[0..7] of LongInt;
  Dup: Boolean;
  I, J: LongInt;
begin
  { Кожен пункт масштабу мусить мати п╕дпис, св╕й напрямок ╕ код д╕╖
    saZoom + K. Порожн╕й п╕дпис означав би вус без напису. }
  N := StarItemCount(stMenuZoom);
  Check(#$CD#$C5#$CE#$C0' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2#$D5' '#$CE#$C5#$D0#$CF#$D2#$CF#$D6#$CE#$A4'', N > 0, IntToStr(N));

  Ok := True;
  Dup := False;
  for K := 0 to N - 1 do
  begin
    It := StarItem(stMenuZoom, K);
    if (It.Text = '') or (It.Act <> saZoom + K) or (It.Sub <> -1) then
      Ok := False;
    Dirs[K] := It.Dir;
  end;
  Check(#$CB#$CF#$D6#$C5#$CE' '#$D0#$D5#$CE#$CB#$D4' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2#$D5' '#$CD#$C1#$A4' '#$D0#$A6#$C4#$D0#$C9#$D3' '#$A6' '#$D3#$D7#$A6#$CA' '#$CB#$CF#$C4'', Ok);

  for I := 0 to N - 1 do
    for J := I + 1 to N - 1 do
      if Dirs[I] = Dirs[J] then
        Dup := True;
  Check(#$CE#$C1#$D0#$D2#$D1#$CD#$CB#$C9' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2#$D5' '#$D2#$A6#$DA#$CE#$A6'', not Dup);

  { Те саме для "Перейти до". }
  N := StarItemCount(stMenuGo);
  Check(#$CD#$C5#$CE#$C0' '#$D0#$C5#$D2#$C5#$C8#$CF#$C4#$D5' '#$CE#$C5#$D0#$CF#$D2#$CF#$D6#$CE#$A4'', N > 0, IntToStr(N));

  Ok := True;
  Dup := False;
  for K := 0 to N - 1 do
  begin
    It := StarItem(stMenuGo, K);
    if (It.Text = '') or (It.Act <> saGo + K) or (It.Sub <> -1) then
      Ok := False;
    Dirs[K] := It.Dir;
  end;
  Check(#$CB#$CF#$D6#$C5#$CE' '#$D0#$D5#$CE#$CB#$D4' '#$D0#$C5#$D2#$C5#$C8#$CF#$C4#$D5' '#$CD#$C1#$A4' '#$D0#$A6#$C4#$D0#$C9#$D3' '#$A6' '#$D3#$D7#$A6#$CA' '#$CB#$CF#$C4'', Ok);

  for I := 0 to N - 1 do
    for J := I + 1 to N - 1 do
      if Dirs[I] = Dirs[J] then
        Dup := True;
  Check(#$CE#$C1#$D0#$D2#$D1#$CD#$CB#$C9' '#$D0#$C5#$D2#$C5#$C8#$CF#$C4#$D5' '#$D2#$A6#$DA#$CE#$A6'', not Dup);
end;

procedure TestSubTargets;
var
  Menus: array[0..3] of LongInt;
  K, M, N, Sub: LongInt;
  It: TStarItem;
  Ok, Found: Boolean;
begin
  { Кожен Sub мусить указувати на РЕАЛЬНЕ меню, а не на вигаданий
    номер: ╕накше вус веде в порожнечу, ╕ п╕дменю не в╕дкри╓ться. }
  Menus[0] := stMenuRoot;
  Menus[1] := stMenuZoom;
  Menus[2] := stMenuGo;
  Menus[3] := stMenuApp;

  Ok := True;
  for M := 0 to High(Menus) do
    for K := 0 to StarItemCount(Menus[M]) - 1 do
    begin
      Sub := StarItem(Menus[M], K).Sub;
      if Sub <> -1 then
      begin
        Found := False;
        { Окрема зм╕нна: FPC забороня╓ присвоювати зм╕нн╕й циклу. }
        for N := 0 to High(Menus) do
          if Menus[N] = Sub then
            Found := True;
        if not Found then
          Ok := False;
      end;
    end;
  Check(#$CB#$CF#$D6#$C5#$CE' Sub '#$D7#$CB#$C1#$DA#$D5#$A4' '#$CE#$C1' '#$CE#$C1#$D1#$D7#$CE#$C5' '#$CD#$C5#$CE#$C0'', Ok);

  { Пункт ╕з п╕дменю не ма╓ водночас мати власну д╕ю - ╕накше
    незрозум╕ло, що станеться при натиску. }
  Ok := True;
  for M := 0 to High(Menus) do
    for K := 0 to StarItemCount(Menus[M]) - 1 do
    begin
      It := StarItem(Menus[M], K);
      if (It.Sub <> -1) and (It.Act <> saNone) then
        Ok := False;
    end;
  Check(#$D0#$D5#$CE#$CB#$D4' '#$A6#$DA' '#$D0#$A6#$C4#$CD#$C5#$CE#$C0' '#$CE#$C5' '#$CD#$C1#$A4' '#$D7#$CC#$C1#$D3#$CE#$CF#$A7' '#$C4#$A6#$A7'', Ok);

  { Зворотне: пункт без п╕дменю мусить мати д╕ю, ╕накше в╕н мертвий. }
  Ok := True;
  for M := 0 to High(Menus) do
    for K := 0 to StarItemCount(Menus[M]) - 1 do
    begin
      It := StarItem(Menus[M], K);
      if (It.Sub = -1) and (It.Act = saNone) then
        Ok := False;
    end;
  Check(#$D0#$D5#$CE#$CB#$D4' '#$C2#$C5#$DA' '#$D0#$A6#$C4#$CD#$C5#$CE#$C0' '#$CD#$C1#$A4' '#$C4#$A6#$C0'', Ok);
end;

procedure TestEye;
begin
  { Оч╕ сидять на (+/-13, -20) з рад╕усом 8. Курсор у центр╕ - ока нема. }
  Check(#$C3#$C5#$CE#$D4#$D2' '#$CE#$C5' '#$D7' '#$CF#$C3#$A6'', StarEye(0, 0) = 0, IntToStr(StarEye(0, 0)));
  Check(#$CD#$A6#$D6' '#$CF#$DE#$C9#$CD#$C1' '#$CF#$CB#$C1' '#$CE#$C5#$CD#$C1'', StarEye(0, -20) = 0, IntToStr(StarEye(0, -20)));

  { Точн╕ центри очей. }
  Check(#$CC#$A6#$D7#$C5' '#$CF#$CB#$CF'', StarEye(-13, -20) = seLeft, IntToStr(StarEye(-13, -20)));
  Check(#$D0#$D2#$C1#$D7#$C5' '#$CF#$CB#$CF'', StarEye(13, -20) = seRight, IntToStr(StarEye(13, -20)));

  { Межа ВХОДИТЬ: умова "> R*R", а не ">=". }
  Check(#$D2#$A6#$D7#$CE#$CF' '#$CE#$C1' '#$CD#$C5#$D6#$A6' '#$CC#$A6#$D7#$CF#$C7#$CF' '#$CF#$CB#$C1'', StarEye(-13 + 8, -20) = seLeft,
    IntToStr(StarEye(-13 + 8, -20)));
  Check(#$DA#$C1' '#$CD#$C5#$D6#$C5#$C0' '#$CE#$C1' '#$CF#$C4#$C9#$CE' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8'', StarEye(-13 + 9, -20) = 0,
    IntToStr(StarEye(-13 + 9, -20)));

  { Симетр╕я: та сама в╕дстань л╕воруч ╕ праворуч да╓ те саме око. }
  Check(#$D3#$C9#$CD#$C5#$D4#$D2#$A6#$D1' '#$D0#$CF' '#$D7#$C5#$D2#$D4#$C9#$CB#$C1#$CC#$A6'', StarEye(-13, -20 - 8) = seLeft,
    IntToStr(StarEye(-13, -20 - 8)));
  Check(#$DA#$C1' '#$D7#$C5#$D2#$D4#$C9#$CB#$C1#$CC#$D8#$CE#$CF#$C0' '#$CD#$C5#$D6#$C5#$C0'', StarEye(-13, -20 - 9) = 0,
    IntToStr(StarEye(-13, -20 - 9)));

  { Далеко в╕д носика - жодного ока. }
  Check(#$C4#$C1#$CC#$C5#$CB#$CF'', StarEye(200, 200) = 0, IntToStr(StarEye(200, 200)));
end;
var
  WantSelftest: Boolean;
  I: Integer;

begin
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_star_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_star: '#$D3#$C1#$CD#$CF#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C1' '#$CC#$CF#$C7#$A6#$CB#$C9' '#$DA#$CF#$D2#$D1#$CE#$CF#$C7#$CF' '#$CD#$C5#$CE#$C0'');
  TestDeadZone;
  TestCardinalAndThresholds;
  TestDiagonals;
  TestDirectionTableAgrees;
  TestLargeOffsets;
  TestItemCount;
  TestRootMenu;
  TestItemBounds;
  TestSubTargets;
  TestZoomAndGoContents;
  TestZoomMenu;
  TestGoMenu;
  TestItemOutOfRange;
  TestFind;
  TestMenuInvariants;
  TestZoomLevels;
  TestAppMenu;
  TestAppFind;
  TestEye;
  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$CE#$C5#$D7#$C4#$C1#$DE': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$B4' '#$CE#$C5#$D7#$C4#$C1#$DE#$A6'');
    Halt(1);
  end;
  WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
  Halt(0);
end.
