{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  vyshnia-m0: демонстрац╕я ╕ перев╕рка ядра UI (в╕ха M0, #948).

    vyshnia-m0                         сцена desktop у терм╕нал╕
    vyshnia-m0 --scene rect|empty      ╕нша сцена
    vyshnia-m0 --pbm FILE              записати кадр у PBM (╕снуючий файл не ч╕па╓)
    vyshnia-m0 --ascii                 без Unicode-блок╕в (для старих терм╕нал╕в)
    vyshnia-m0 --invert                для св╕тлого фону терм╕нала
    vyshnia-m0 --selftest              перев╕рки в╕дс╕кання й формату
    vyshnia-m0 --selftest-quick        т╕ сам╕, але коротша "мавпа" (швидка перев╕рка на хост╕)
    vyshnia-m0 --fb [ПРИСТР╤Й]         показати у фреймбуфер╕ Linux (типово /dev/fb0)
    vyshnia-m0 --desktop [ПРИСТР╤Й]    ╕нтерактивно: в╕кна й миша на фреймбуфер╕ Linux
    vyshnia-m0 --journal ФАЙЛ          з --desktop: дописувати под╕╖ (миша, клав╕атура) у журнал
    vyshnia-m0 --replay ФАЙЛ           виконати записаний журнал ╕ показати п╕дсумковий кадр
    vyshnia-m0 --showcase              з --replay: на кадр╕ показу 480x270 ╕з текстом (як у --desktop)
    vyshnia-m0 --hold N                тримати кадр N секунд (типово без к╕нця)

  Коди виходу: 0 усп╕х, 1 помилка перев╕рки чи запису, 2 помилка використання.
}
program vyshnia_m0;

{$mode objfpc}{$H+}{$X+}
{ Модул╕ поза текою програми. Редактор переда╓ цей шлях комп╕лятору для вс╕х
  модул╕в, тож Вишню можна з╕брати з ╖╖ ж редактора клав╕шею F9. }
{$UNITPATH ../../tools/pascal}

uses
  {$IFDEF WINDOWS}Windows,{$ENDIF}
  {$IFDEF UNIX}BaseUnix,{$ENDIF}
  SysUtils, Classes, vy_os_types, vy_os, vy_region, vy_frame, vy_out, vy_scene, vy_fb, vy_wm, vy_replay, vy_run,
  vy_events, vy_access, vy_cmd, vy_input, vy_text, vy_cells, vy_proto, vy_proc, vy_ctrl, vy_core, vy_fm, vy_layout, vy_screen, vy_settings, vy_net, vy_clock, vy_galaxy, vy_star, vy_ornament, vy_seed, vy_frametime, vy_icons, vy_shepherd, vy_realfs, vy_sysinfo, vy_install_app, vy_install_host, vy_install_pkgs_host, vy_editor_host, vy_packages_host, vy_install_hw, vy_hw_sysfs, vy_hw_report, vy_hw_modules, vy_hw_profile, vy_install_dlg, vy_install, vy_install_plan, vy_dock;

var
  Failures: LongInt = 0;
  MonkeySteps: LongInt = 3000;     { --selftest-quick робить ╖х менше: швидка перев╕рка на хост╕ }

{ Пор╕вню╓мо байти, а не локальн╕ кодов╕ стор╕нки: ц╕ оч╕куван╕ UTF-8
  посл╕довност╕ мають бути однаковими на Linux ╕ Windows. }
function SameRawBytes(const Actual, Expected: RawByteString): Boolean;
var
  I: LongInt;
begin
  Result := False;
  if Length(Actual) <> Length(Expected) then
    Exit;
  for I := 1 to Length(Actual) do
    if Ord(Actual[I]) <> Ord(Expected[I]) then
      Exit;
  Result := True;
end;

procedure Check(const Name: string; Cond: Boolean);
begin
  if Cond then
    WriteLn('ok   ', Name)
  else
  begin
    WriteLn('FAIL ', Name);
    Inc(Failures);
  end;
end;

function CountBlack(const F: TFrame): LongInt;
var
  X, Y: LongInt;
begin
  Result := 0;
  for Y := 0 to F.Height - 1 do
    for X := 0 to F.Width - 1 do
      if FrameGet(F, X, Y) then
        Inc(Result);
end;

procedure SelfTest;
var
  F: TFrame;
  Info: TFbInfo;
  Buf: array of Byte;
  Sc, Ox, Oy: LongInt;
  Padding: Boolean;
  Y: LongInt;
begin
  FrameInit(F, 10, 4);
  Check('stride 10 '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7' = 2 '#$C2#$C1#$CA#$D4#$C9'', F.Stride = 2);
  Check(#$CE#$CF#$D7#$C9#$CA' '#$CB#$C1#$C4#$D2' '#$C2#$A6#$CC#$C9#$CA'', CountBlack(F) = 0);
  FrameSet(F, 0, 0, True);
  Check(#$D0#$A6#$CB#$D3#$C5#$CC#$D8' (0,0) = '#$D3#$D4#$C1#$D2#$DB#$C9#$CA' '#$C2#$A6#$D4' '#$D0#$C5#$D2#$DB#$CF#$C7#$CF' '#$C2#$C1#$CA#$D4#$C1'', F.Bits[0] = $80);
  FrameSet(F, 9, 0, True);
  Check(#$D0#$A6#$CB#$D3#$C5#$CC#$D8' (9,0) = '#$C2#$A6#$D4' 6 '#$C4#$D2#$D5#$C7#$CF#$C7#$CF' '#$C2#$C1#$CA#$D4#$C1'', F.Bits[1] = $40);
  FrameSet(F, -1, 0, True);
  FrameSet(F, 10, 0, True);
  FrameSet(F, 0, -1, True);
  FrameSet(F, 0, 4, True);
  Check(#$D0#$A6#$CB#$D3#$C5#$CC#$D8' '#$D0#$CF#$DA#$C1' '#$CB#$C1#$C4#$D2#$CF#$CD' '#$A6#$C7#$CE#$CF#$D2#$D5#$A4#$D4#$D8#$D3#$D1'', CountBlack(F) = 2);
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$D0#$CF#$DA#$C1' '#$CB#$C1#$C4#$D2#$CF#$CD' = '#$C2#$A6#$CC#$C9#$CA'', not FrameGet(F, 99, 99));
  FillRect(F, -5, -5, 100, 100, PatBlack);
  Check(#$DA#$C1#$CC#$C9#$D7#$CB#$C1' '#$C2#$A6#$CC#$D8#$DB#$C1' '#$DA#$C1' '#$CB#$C1#$C4#$D2' '#$D7#$A6#$C4#$D3#$A6#$CB#$C1#$A4#$D4#$D8#$D3#$D1'', CountBlack(F) = 40);
  Padding := True;
  for Y := 0 to 3 do
    if (F.Bits[Y * 2 + 1] and $3F) <> 0 then
      Padding := False;
  Check(#$C2#$A6#$D4#$C9'-'#$DA#$C1#$D0#$CF#$D7#$CE#$C0#$D7#$C1#$DE#$A6' '#$D2#$D1#$C4#$CB#$C1' '#$CC#$C9#$DB#$C1#$C0#$D4#$D8#$D3#$D1' '#$CE#$D5#$CC#$D1#$CD#$C9'', Padding);
  FillRect(F, 5, 5, 5, 5, PatBlack);
  FillRect(F, 3, 3, 2, 2, PatBlack);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$A6' '#$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CA' '#$D0#$D2#$D1#$CD#$CF#$CB#$D5#$D4#$CE#$C9#$CB' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$CD#$A6#$CE#$D1#$C0#$D4#$D8'', CountBlack(F) = 40);
  FrameInit(F, 0, 0);
  FillRect(F, 0, 0, 10, 10, PatBlack);
  Check(#$CB#$C1#$C4#$D2' 0x0 '#$CE#$C5' '#$D0#$C1#$C4#$C1#$A4'', Length(F.Bits) = 0);
  FrameInit(F, 16, 16);
  FillRect(F, 0, 0, 16, 16, PatGray50);
  Check(#$D3#$A6#$D2#$C5' 50% = '#$D2#$A6#$D7#$CE#$CF' '#$D0#$CF#$CC#$CF#$D7#$C9#$CE#$C1' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7'', CountBlack(F) = 128);
  FrameInit(F, 16, 16);
  FillRect(F, 3, 0, 11, 8, PatGray50);
  Check(#$D7#$A6#$DA#$C5#$D2#$D5#$CE#$CF#$CB' '#$D0#$D2#$C9#$D7''''#$D1#$DA#$C1#$CE#$C9#$CA' '#$C4#$CF' '#$C7#$CC#$CF#$C2#$C1#$CC#$D8#$CE#$C9#$C8' '#$CB#$CF#$CF#$D2#$C4#$C9#$CE#$C1#$D4'', FrameGet(F, 3, 0) = FrameGet(F, 11, 8));
  { фреймбуфер: 32 б╕ти XRGB }
  Info.Width := 240; Info.Height := 170; Info.Bpp := 32; Info.Stride := 240 * 4;
  Info.RedOff := 16; Info.RedLen := 8; Info.GreenOff := 8; Info.GreenLen := 8;
  Info.BlueOff := 0; Info.BlueLen := 8;
  Check(#$D5#$D0#$C1#$CB#$CF#$D7#$CB#$C1' '#$C2#$A6#$CC#$CF#$C7#$CF' '#$D7' XRGB8888', PackRgb(Info, 255, 255, 255) = $00FFFFFF);
  Check(#$D5#$D0#$C1#$CB#$CF#$D7#$CB#$C1' R '#$D5' XRGB8888', PackRgb(Info, 255, 0, 0) = $00FF0000);
  Info.Bpp := 16; Info.RedOff := 11; Info.RedLen := 5; Info.GreenOff := 5; Info.GreenLen := 6;
  Info.BlueOff := 0; Info.BlueLen := 5;
  Check(#$D5#$D0#$C1#$CB#$CF#$D7#$CB#$C1' '#$C2#$A6#$CC#$CF#$C7#$CF' '#$D7' RGB565', PackRgb(Info, 255, 255, 255) = $FFFF);
  FrameInit(F, 120, 80);
  Info.Width := 359; Info.Height := 250;
  Check(#$C5#$CB#$D2#$C1#$CE' '#$CD#$C5#$CE#$DB#$C9#$CA' '#$DA#$C1' 3x '#$CD#$C1#$D3#$DB#$D4#$C1#$C2' '#$CC#$C9#$DB#$C1#$A4' 2x', FbScale(Info, F, Sc, Ox, Oy) and (Sc = 2));
  Info.Width := 100;
  Check(#$C5#$CB#$D2#$C1#$CE' '#$CD#$C5#$CE#$DB#$C9#$CA' '#$DA#$C1' '#$CB#$C1#$C4#$D2' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not FbScale(Info, F, Sc, Ox, Oy));
  Info.Width := 480; Info.Height := 320; Info.Bpp := 32; Info.Stride := 480 * 4;
  Info.RedOff := 16; Info.RedLen := 8; Info.GreenOff := 8; Info.GreenLen := 8;
  Info.BlueOff := 0; Info.BlueLen := 8;
  FbScale(Info, F, Sc, Ox, Oy);
  Check(#$CD#$C1#$D3#$DB#$D4#$C1#$C2' 4x '#$C3#$C5#$CE#$D4#$D2#$D5#$A4#$D4#$D8#$D3#$D1' '#$C2#$C5#$DA' '#$DA#$D3#$D5#$D7#$D5'', (Sc = 4) and (Ox = 0) and (Oy = 0));
  FrameSet(F, 0, 0, True);
  SetLength(Buf, Info.Stride * Info.Height);
  Check(#$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1' '#$D7' '#$D0#$C1#$CD''''#$D1#$D4#$D8'', RenderToBuffer(Info, F, @Buf[0]));
  Check(#$DE#$CF#$D2#$CE#$C9#$CA' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8' '#$CB#$C1#$C4#$D2#$D5' = '#$CB#$CF#$CC#$A6#$D2' '#$A6#$CE#$CB#$D5' '#$D7' '#$D5#$D3#$A6#$C8' 4x4', (Buf[0] = InkB) and (Buf[3 * Info.Stride + 12] = InkB));
  Check(#$CE#$C1#$D3#$D4#$D5#$D0#$CE#$C9#$CA' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8' = '#$CB#$CF#$CC#$A6#$D2' '#$D0#$C1#$D0#$C5#$D2#$D5'', Buf[16] = PaperB);
end;

function SameFrames(const A, B: TFrame): Boolean;
var
  I: LongInt;
begin
  Result := (A.Width = B.Width) and (A.Height = B.Height) and (Length(A.Bits) = Length(B.Bits));
  if Result then
    for I := 0 to High(A.Bits) do
      if A.Bits[I] <> B.Bits[I] then
        Exit(False);
end;

{ Викону╓ сценар╕й ╕ перев╕ря╓: малювання по областях == повне малювання. }
var
  ShowMode: Boolean = False;   { RunScript на кадр╕ показу 480x270 зам╕сть малого }

function RunScript(const Name: string; const Script: array of string;
  out Wm: TWm; out Final: TFrame): Boolean;
var
  Ref: TFrame;
  K, PX, PY: LongInt;
  Err: string;
begin
  if ShowMode then
    BuildShowcase(Wm, Final)
  else
    BuildDesktop(Wm, Final);
  PX := 0; PY := 0;
  for K := 0 to High(Script) do
  begin
    Err := ReplayLine(Wm, Final, PX, PY, Script[K]);
    if Err <> '' then
    begin
      WriteLn('  ', Err);
      Exit(False);
    end;
  end;
  FrameInit(Ref, Final.Width, Final.Height);
  WmPaintReference(Wm, Ref);
  Result := SameFrames(Final, Ref);
  Check(#$D2#$C5#$C7#$A6#$CF#$CE#$C1#$CC#$D8#$CE#$C5' '#$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1' == '#$D0#$CF#$D7#$CE#$C5': ' + Name, Result);
end;

procedure WmSelfTest;
var
  Wm: TWm;
  Final, Whole: TFrame;
  R: TRegion;
begin
  { област╕ }
  SetLength(R, 0);
  RgnAddRect(R, MakeRect(0, 0, 10, 10));
  RgnAddRect(R, MakeRect(5, 5, 15, 15));
  Check(#$CF#$C2''''#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$C4#$D5#$C2#$CC#$C0#$A4' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6'', RgnArea(R) = 100 + 100 - 25);
  RgnSubtractRect(R, MakeRect(0, 0, 100, 7));
  Check(#$D7#$A6#$C4#$CE#$A6#$CD#$C1#$CE#$CE#$D1' '#$DA#$CD#$C5#$CE#$DB#$D5#$A4' '#$D0#$CC#$CF#$DD#$D5'', RgnArea(R) = 95);
  RgnIntersectRect(R, MakeRect(0, 0, 8, 8));
  Check(#$D0#$C5#$D2#$C5#$D4#$C9#$CE' '#$CF#$C2#$D2#$A6#$DA#$C1#$A4' '#$CF#$C2#$CC#$C1#$D3#$D4#$D8'', RgnArea(R) = 8 * 1);
  Check(#$D4#$CF#$DE#$CB#$C1' '#$D7' '#$CF#$C2#$CC#$C1#$D3#$D4#$A6'', RgnContains(R, 3, 7) and (not RgnContains(R, 3, 6)));

  { сцена M0 по областях зб╕га╓ться з еталоном }
  BuildDesktop(Wm, Final);
  FrameInit(Whole, SceneWidth, SceneHeight);
  WmPaintReference(Wm, Whole);
  Check(#$D3#$C3#$C5#$CE#$C1' '#$DA#$C1' '#$CF#$C2#$CC#$C1#$D3#$D4#$D1#$CD#$C9' == '#$D0#$CF#$D7#$CE#$C5' '#$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1'', SameFrames(Final, Whole));

  { перетягування переднього в╕кна за заголовок }
  RunScript(#$D0#$C5#$D2#$C5#$D4#$D1#$C7#$D5#$D7#$C1#$CE#$CE#$D1'', ['m 30 47', 'd', 'm 50 30', 'm 60 40', 'u'], Wm, Final);
  Check(#$D7#$A6#$CB#$CE#$CF' '#$DA#$D3#$D5#$CE#$D5#$CC#$CF#$D3#$D1' '#$CE#$C1' (+30,-7)', (Wm.Win[2].X = 52) and (Wm.Win[2].Y = 37));
  { п╕дн╕мання заднього в╕кна кл╕ком по т╕лу }
  RunScript(#$D0#$A6#$C4#$CE#$A6#$CD#$C1#$CE#$CE#$D1'', ['m 15 40', 'd', 'u'], Wm, Final);
  Check(#$DA#$C1#$C4#$CE#$A4' '#$D7#$A6#$CB#$CE#$CF' '#$D3#$D4#$C1#$CC#$CF' '#$D0#$C5#$D2#$C5#$C4#$CE#$A6#$CD'', (Wm.Win[2].X = 8) and (Wm.Win[2].Y = 16) and (Wm.Count = 3));
  { закриття }
  RunScript(#$DA#$C1#$CB#$D2#$C9#$D4#$D4#$D1'', ['m 57 48', 'd', 'u'], Wm, Final);
  Check(#$D7#$A6#$CB#$CE#$CF' '#$DA#$C1#$CB#$D2#$C9#$D4#$CF'', Wm.Count = 2);
  { меж╕ екрана }
  RunScript(#$CD#$C5#$D6#$A6'', ['m 30 47', 'd', 'm 400 400', 'u'], Wm, Final);
  Check(#$D7#$A6#$CB#$CE#$CF' '#$CE#$C5' '#$D7#$C9#$C8#$CF#$C4#$C9#$D4#$D8' '#$DA#$C1' '#$C5#$CB#$D2#$C1#$CE'', (Wm.Win[2].X = 120 - 44 - 2) and (Wm.Win[2].Y = 80 - 30 - 2));
  RunScript(#$CE#$C1#$C4' '#$D3#$D4#$D2#$A6#$DE#$CB#$CF#$C0' '#$CD#$C5#$CE#$C0'', ['m 30 47', 'd', 'm 30 -50', 'u'], Wm, Final);
  Check(#$D7#$A6#$CB#$CE#$CF' '#$CE#$C5' '#$DA#$C1#$C8#$CF#$C4#$C9#$D4#$D8' '#$CE#$C1' '#$D3#$D4#$D2#$A6#$DE#$CB#$D5' '#$CD#$C5#$CE#$C0'', Wm.Win[2].Y = MenuBarH);
  { складний сеанс }
  RunScript(#$D3#$CB#$CC#$C1#$C4#$CE#$C9#$CA' '#$D3#$C5#$C1#$CE#$D3'',
    ['m 70 50', 'd', 'u', 'm 50 32', 'd', 'm 20 25', 'm 10 60', 'u',
     'm 15 20', 'd', 'm 90 50', 'u', 'm 5 5', 'd', 'u'], Wm, Final);
  { розгортання переднього в╕кна кнопкою у заголовку }
  RunScript(#$D2#$CF#$DA#$C7#$CF#$D2#$D4#$C1#$CE#$CE#$D1'', ['m 50 48', 'd', 'u'], Wm, Final);
  Check(#$D7#$A6#$CB#$CE#$CF' '#$D2#$CF#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$CF' '#$D0#$A6#$C4' '#$D3#$D4#$D2#$A6#$DE#$CB#$CF#$C0' '#$CD#$C5#$CE#$C0'',
        Wm.Win[2].Maxed and (Wm.Win[2].X = 0) and (Wm.Win[2].Y = MenuBarH) and
        (Wm.Win[2].W = 120) and (Wm.Win[2].H = 80 - MenuBarH));
  { розгорнуте в╕кно не тягнеться }
  RunScript(#$D2#$CF#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$C5' '#$CE#$C5' '#$D4#$D1#$C7#$CE#$C5#$D4#$D8#$D3#$D1'', ['m 50 48', 'd', 'u', 'm 30 15', 'd', 'm 60 40', 'u'], Wm, Final);
  Check(#$D2#$CF#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$C5' '#$D7#$A6#$CB#$CE#$CF' '#$CC#$C9#$DB#$C9#$CC#$CF#$D3#$D8' '#$CE#$C1' '#$CD#$A6#$D3#$C3#$A6'', Wm.Win[2].Maxed and (Wm.Win[2].X = 0) and (Wm.Win[2].Y = MenuBarH));
  { в╕дновлення кнопкою з╕ стр╕чки меню }
  RunScript(#$D7#$A6#$C4#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$D1'', ['m 50 48', 'd', 'u', 'm 104 5', 'd', 'u'], Wm, Final);
  Check(#$D7#$A6#$CB#$CE#$CF' '#$D7#$A6#$C4#$CE#$CF#$D7#$CC#$C5#$CE#$CF' '#$CE#$C1' '#$D3#$D4#$C1#$D2#$C5' '#$CD#$A6#$D3#$C3#$C5'',
        (not Wm.Win[2].Maxed) and (Wm.Win[2].X = 22) and (Wm.Win[2].Y = 44) and
        (Wm.Win[2].W = 44) and (Wm.Win[2].H = 30));
  { закриття розгорнутого в╕кна кнопкою з╕ стр╕чки меню }
  RunScript(#$DA#$C1#$CB#$D2#$C9#$D4#$D4#$D1' '#$D2#$CF#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$CF#$C7#$CF'', ['m 50 48', 'd', 'u', 'm 112 5', 'd', 'u'], Wm, Final);
  Check(#$D2#$CF#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$C5' '#$D7#$A6#$CB#$CE#$CF' '#$DA#$C1#$CB#$D2#$C9#$D4#$CF'', Wm.Count = 2);
  { розгортання заднього в╕кна п╕дн╕ма╓ його }
  RunScript(#$D2#$CF#$DA#$C7#$CF#$D2#$D4#$C1#$CE#$CE#$D1' '#$DA#$C1#$C4#$CE#$D8#$CF#$C7#$CF'', ['m 80 32', 'd', 'u'], Wm, Final);
  Check(#$DA#$C1#$C4#$CE#$A4' '#$D7#$A6#$CB#$CE#$CF' '#$D2#$CF#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$CF' '#$CA' '#$D3#$D4#$C1#$CC#$CF' '#$D0#$C5#$D2#$C5#$C4#$CE#$A6#$CD'', Wm.Win[2].Maxed and (Wm.Win[2].SX = 40) and (Wm.Win[2].SW = 56));
  { кл╕к у стр╕чку меню без розгорнутого в╕кна н╕чого не робить }
  BuildDesktop(Wm, Final);
  RunScript(#$D3#$D4#$D2#$A6#$DE#$CB#$C1' '#$CD#$C5#$CE#$C0' '#$C2#$C5#$DA' '#$D2#$CF#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$CF#$C7#$CF'', ['m 104 5', 'd', 'u'], Wm, Final);
  Check(#$D3#$D4#$D2#$A6#$DE#$CB#$C1' '#$CD#$C5#$CE#$C0' '#$CE#$C5' '#$DE#$A6#$D0#$C1#$A4' '#$D7#$A6#$CB#$CF#$CE'', (Wm.Count = 3) and (Wm.Win[2].X = 22));
  { посл╕довн╕сть розгортань ╕ в╕дновлень }
  RunScript(#$D2#$CF#$DA#$C7#$CF#$D2#$D4#$C1#$CE#$CE#$D1' '#$CA' '#$D7#$A6#$C4#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$D1' '#$D0#$CF' '#$DE#$C5#$D2#$DA#$A6'',
    ['m 50 48', 'd', 'u', 'm 104 5', 'd', 'u', 'm 80 32', 'd', 'u', 'm 104 5', 'd', 'u',
     'm 15 40', 'd', 'u', 'm 12 18', 'd', 'u'], Wm, Final);
  { кл╕к повз в╕кна не зм╕ню╓ порядок }
  BuildDesktop(Wm, Final);
  RunScript(#$CB#$CC#$A6#$CB' '#$D0#$CF#$D7#$DA' '#$D7#$A6#$CB#$CE#$C1'', ['m 110 70', 'd', 'u'], Wm, Final);
  Check(#$D0#$CF#$D2#$D1#$C4#$CF#$CB' '#$D7#$A6#$CB#$CF#$CE' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C9#$D7#$D3#$D1'', (Wm.Count = 3) and (Wm.Win[2].X = 22));
end;

procedure M2SelfTest;
var
  Wm: TWm;
  Final: TFrame;
  Q: TEventQueue;
  E: TEvent;
  Reg: TCmdRegistry;
  K, J, Key, Mods: LongInt;
  Ok: Boolean;
  Err: string;
const
  AllKeys: array[0..12] of LongInt =
    (kBackspace, kTab, kEnter, kEsc, kSpace, kLeft, kRight, kUp, kDown, kF1, kF1 + 11, Ord('a'), Ord('0'));
begin
  { клав╕ш╕ й записи журналу }
  Check('alt+f4 '#$D2#$CF#$DA#$C2#$C9#$D2#$C1#$A4#$D4#$D8#$D3#$D1'', ParseBinding('alt+f4', Key, Mods) and (Key = kF1 + 3) and (Mods = modAlt));
  Check('super+up '#$D2#$CF#$DA#$C2#$C9#$D2#$C1#$A4#$D4#$D8#$D3#$D1'', ParseBinding('super+up', Key, Mods) and (Key = kUp) and (Mods = modSuper));
  Check(#$D0#$CF#$D2#$D1#$C4#$CF#$CB' '#$CD#$CF#$C4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$A6#$D7' '#$C4#$CF#$D7#$A6#$CC#$D8#$CE#$C9#$CA'', ParseBinding('Shift+Ctrl+F10', Key, Mods) and (Key = kF1 + 9) and (Mods = modCtrl or modShift));
  Check(#$D4#$C5#$CB#$D3#$D4' '#$D0#$D2#$C9#$D7''''#$D1#$DA#$CB#$C9' '#$CB#$C1#$CE#$CF#$CE#$A6#$DE#$CE#$C9#$CA'', BindingText(Key, Mods) = 'ctrl+shift+f10');
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$CA' '#$C8#$C9#$C2#$CE#$C1' '#$CB#$CC#$C1#$D7#$A6#$DB#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$C0#$D4#$D8#$D3#$D1'',
        (not ParseBinding('', Key, Mods)) and (not ParseBinding('ctrl+', Key, Mods)) and
        (not ParseBinding('ctrl+ctrl+w', Key, Mods)) and (not ParseBinding('foo+w', Key, Mods)) and
        (not ParseBinding('f13', Key, Mods)) and (not ParseBinding('ab', Key, Mods)));
  Ok := True;
  for K := 0 to 3 do
  begin
    case K of
      0: E := MakeMouse(evMouseMove, 12, 34);
      1: E := MakeMouse(evMouseDown, 5, 6);
      2: E := MakeMouse(evMouseUp, 5, 6);
      3: E := MakeKey(kEsc, 0);
    end;
    Ok := Ok and (LineToEvent(EventToLine(E), 5, 6, E) = '') and (EventToLine(E) <> '');
  end;
  Check(#$DA#$C1#$D0#$C9#$D3' '#$D0#$CF#$C4#$A6#$A7' '#$CA' '#$CE#$C1#$DA#$C1#$C4' '#$C2#$C5#$DA' '#$D7#$D4#$D2#$C1#$D4'', Ok);
  Ok := True;
  for J := 0 to High(AllKeys) do
  begin
    K := AllKeys[J];
    Ok := Ok and ParseBinding(BindingText(K, modCtrl or modAlt), Key, Mods) and (Key = K) and (Mods = modCtrl or modAlt);
  end;
  Check(#$CB#$CF#$D6#$CE#$C1' '#$CB#$CC#$C1#$D7#$A6#$DB#$C1' '#$D0#$C5#$D2#$C5#$D6#$C9#$D7#$C1#$A4' '#$DA#$C1#$D0#$C9#$D3' '#$A6' '#$D2#$CF#$DA#$C2#$A6#$D2' ('#$DA#$CF#$CB#$D2#$C5#$CD#$C1' '#$CB#$CF#$C4#$C9' '#$D0#$CF#$CE#$C1#$C4' 255)', Ok);
  Check(#$D2#$D1#$C4#$CF#$CB' k '#$C2#$C5#$DA' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', LineToEvent('k', 0, 0, E) <> '');
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$CB#$CC#$C1#$D7#$A6#$DB#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', LineToEvent('k ctrl+'#$DD'', 0, 0, E) <> '');
  Check('Linux: Ctrl '#$A6' Alt '#$C3#$C5' '#$CD#$CF#$C4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$C9', W '#$C3#$C5' '#$CB#$CC#$C1#$D7#$A6#$DB#$C1'',
        (LinuxModifier(29) = modCtrl) and (LinuxModifier(56) = modAlt) and (LinuxKeyToKey(17) = Ord('w')) and
        (LinuxKeyToKey(68) = kF1 + 9) and (LinuxKeyToKey(15) = kTab) and (LinuxKeyToKey(999) = 0));

  { черга: переповнення це в╕дмова, а не пад╕ння }
  QueueInit(Q);
  Ok := True;
  for K := 1 to QueueCap do
    Ok := Ok and QueuePush(Q, MakeKey(kEsc, 0));
  Check(#$DE#$C5#$D2#$C7#$C1' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' '#$D3#$D4#$A6#$CC#$D8#$CB#$C9', '#$D3#$CB#$A6#$CC#$D8#$CB#$C9' '#$D7#$CD#$A6#$DD#$D5#$A4'', Ok and (Q.Count = QueueCap));
  Check(#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$C1' '#$DE#$C5#$D2#$C7#$C1' '#$D7#$A6#$C4#$CD#$CF#$D7#$CC#$D1#$A4' '#$CA' '#$D2#$C1#$C8#$D5#$A4' '#$D7#$D4#$D2#$C1#$D4#$C9'', (not QueuePush(Q, MakeKey(kEsc, 0))) and (Q.Dropped = 1));
  Ok := True;
  for K := 1 to QueueCap do
    Ok := Ok and QueuePop(Q, E);
  Check(#$DE#$C5#$D2#$C7#$C1' '#$D7#$A6#$C4#$C4#$C1#$A4' '#$D7#$D3#$C5' '#$D5' '#$D0#$CF#$D2#$D1#$C4#$CB#$D5' '#$CE#$C1#$C4#$C8#$CF#$C4#$D6#$C5#$CE#$CE#$D1'', Ok and (not QueuePop(Q, E)));

  { ре╓стр команд: однаковий стандарт у вс╕х }
  RegInit(Reg);
  RegisterStandard(Reg);
  Check(#$D3#$D4#$C1#$CE#$C4#$C1#$D2#$D4#$CE#$C9#$CA' '#$CE#$C1#$C2#$A6#$D2' '#$DA#$C1#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$D7#$C1#$CE#$CF' (quit '#$C2#$C5#$DA' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6')', Reg.Count = cmCount - 5);
  Check(#$CE#$C5#$D3#$D4#$C1#$CE#$C4#$C1#$D2#$D4#$CE#$C1' '#$CB#$CC#$C1#$D7#$A6#$DB#$C1' '#$C4#$CC#$D1' "'#$DA#$C1#$CB#$D2#$C9#$D4#$C9'" '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', RegisterCommand(Reg, 'close', 'ctrl+q') <> '');
  RegInit(Reg);
  Check('"'#$DA#$C1#$CB#$D2#$C9#$D4#$C9'" '#$DA#$A6' '#$D3#$D4#$C1#$CE#$C4#$C1#$D2#$D4#$CE#$CF#$C0' '#$CB#$CC#$C1#$D7#$A6#$DB#$C5#$C0' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', RegisterCommand(Reg, 'close', 'alt+f4') = '');
  Check('"'#$DA#$C1#$CB#$D2#$C9#$D4#$C9'" '#$C4#$D7#$A6#$DE#$A6' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', RegisterCommand(Reg, 'close', 'alt+f4') <> '');
  Check('"'#$DA#$C1#$CB#$D2#$C9#$D4#$C9'" '#$DA' ctrl+q '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', RegisterCommand(Reg, 'close', 'ctrl+q') <> '');
  RegInit(Reg);
  Check('"'#$DA#$C1#$CB#$D2#$C9#$D4#$C9'" '#$DA' ctrl+q '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1' '#$CA' '#$D5' '#$DE#$C9#$D3#$D4#$CF#$CD#$D5' '#$D2#$C5#$A4#$D3#$D4#$D2#$A6'', RegisterCommand(Reg, 'close', 'ctrl+q') <> '');
  Check(#$CE#$C5#$D3#$D4#$C1#$CE#$C4#$C1#$D2#$D4#$CE#$C1' '#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$CE#$C5' '#$C2#$C5#$D2#$C5' '#$CB#$CC#$C1#$D7#$A6#$DB#$D5' '#$D3#$D4#$C1#$CE#$C4#$C1#$D2#$D4#$CE#$CF#$A7'', RegisterCommand(Reg, 'save', 'alt+f4') <> '');
  Check(#$CE#$C5#$D3#$D4#$C1#$CE#$C4#$C1#$D2#$D4#$CE#$C1' '#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$DA' '#$D7#$A6#$CC#$D8#$CE#$CF#$C0' '#$CB#$CC#$C1#$D7#$A6#$DB#$C5#$C0' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', RegisterCommand(Reg, 'save', 'ctrl+s') = '');
  Check(#$DA#$C1#$CA#$CE#$D1#$D4#$C1' '#$CB#$CC#$C1#$D7#$A6#$DB#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', RegisterCommand(Reg, 'save-as', 'ctrl+s') <> '');
  Check(#$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C1' '#$CB#$CC#$C1#$D7#$A6#$DB#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', RegisterCommand(Reg, 'open', 'ctrl+') <> '');
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$CE#$C1#$DA#$D7#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', RegisterCommand(Reg, '', 'ctrl+o') <> '');

  { клав╕атура в сцен╕: кожен сценар╕й ма╓ зб╕гатися з повним малюванням }
  RunScript('alt+f4 '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$D0#$C5#$D2#$C5#$C4#$CE#$A4' '#$D7#$A6#$CB#$CE#$CF'', ['k alt+f4'], Wm, Final);
  Check(#$D0#$C5#$D2#$C5#$C4#$CE#$A4' '#$D7#$A6#$CB#$CE#$CF' '#$DA#$C1#$CB#$D2#$C9#$D4#$CF' '#$CB#$CC#$C1#$D7#$A6#$DB#$C5#$C0'', (Wm.Count = 2) and (Wm.Win[1].X = 40));
  RunScript('super+up '#$D2#$CF#$DA#$C7#$CF#$D2#$D4#$C1#$A4', '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$CF' '#$D7#$A6#$C4#$CE#$CF#$D7#$CC#$C0#$A4'', ['k super+up'], Wm, Final);
  Check(#$D2#$CF#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$CF' '#$CB#$CC#$C1#$D7#$A6#$DB#$C5#$C0'', Wm.Win[2].Maxed);
  RunScript('super+up '#$C4#$D7#$A6#$DE#$A6'', ['k super+up', 'k super+up'], Wm, Final);
  Check(#$D7#$A6#$C4#$CE#$CF#$D7#$CC#$C5#$CE#$CF' '#$CB#$CC#$C1#$D7#$A6#$DB#$C5#$C0'', (not Wm.Win[2].Maxed) and (Wm.Win[2].X = 22) and (Wm.Win[2].W = 44));
  RunScript('alt+tab '#$CF#$C2#$C8#$CF#$C4#$C9#$D4#$D8' '#$D7#$A6#$CB#$CE#$C1'', ['k alt+tab'], Wm, Final);
  Check(#$CE#$C1#$CA#$C4#$C1#$CC#$D8#$DB#$C5' '#$D7#$A6#$CB#$CE#$CF' '#$D3#$D4#$C1#$CC#$CF' '#$D0#$C5#$D2#$C5#$C4#$CE#$A6#$CD'', (Wm.Win[2].X = 8) and (Wm.Win[2].Y = 16));
  RunScript('alt+tab '#$D4#$D2#$C9#$DE#$A6' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$D0#$CF#$D2#$D1#$C4#$CF#$CB'', ['k alt+tab', 'k alt+tab', 'k alt+tab'], Wm, Final);
  Check(#$D0#$CF#$D2#$D1#$C4#$CF#$CB' '#$D0#$A6#$D3#$CC#$D1' '#$CB#$CF#$CC#$C1' '#$D4#$CF#$CA' '#$D3#$C1#$CD#$C9#$CA'', (Wm.Win[0].X = 8) and (Wm.Win[2].X = 22));
  RunScript('f10 '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$CD#$C5#$CE#$C0'', ['k f10'], Wm, Final);
  Check(#$CD#$C5#$CE#$C0' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$C5' '#$CE#$C1' '#$D0#$C5#$D2#$DB#$CF#$CD#$D5' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CB#$D5'', Wm.MenuSel = 0);
  RunScript(#$D3#$D4#$D2#$A6#$CC#$CB#$C9' '#$C8#$CF#$C4#$D1#$D4#$D8' '#$D0#$CF' '#$CD#$C5#$CE#$C0'', ['k f10', 'k right', 'k right', 'k right', 'k left'], Wm, Final);
  Check(#$D7#$C9#$C2#$A6#$D2' '#$CF#$C2#$C5#$D2#$CE#$D5#$D7#$D3#$D1' '#$D0#$CF' '#$CB#$CF#$CC#$D5' '#$CA' '#$D0#$CF#$D7#$C5#$D2#$CE#$D5#$D7#$D3#$D1'', Wm.MenuSel = 2);
  RunScript('esc '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$CD#$C5#$CE#$C0'', ['k f10', 'k right', 'k esc'], Wm, Final);
  Check(#$CD#$C5#$CE#$C0' '#$DA#$C1#$CB#$D2#$C9#$D4#$C5'', Wm.MenuSel = -1);
  RunScript('f10 '#$C4#$D7#$A6#$DE#$A6'', ['k f10', 'k f10'], Wm, Final);
  Check('f10 '#$C4#$D7#$A6#$DE#$A6' '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$CD#$C5#$CE#$C0'', Wm.MenuSel = -1);
  RunScript(#$CB#$CC#$A6#$CB' '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$CD#$C5#$CE#$C0'', ['k f10', 'm 110 70', 'd', 'u'], Wm, Final);
  Check(#$CB#$CC#$A6#$CB' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$CE#$C0' '#$DA#$C1#$CB#$D2#$C9#$D7' '#$CA#$CF#$C7#$CF'', Wm.MenuSel = -1);
  RunScript(#$D3#$D4#$D2#$A6#$CC#$CB#$C9' '#$C2#$C5#$DA' '#$CD#$C5#$CE#$C0' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D2#$CF#$C2#$CC#$D1#$D4#$D8'', ['k left', 'k right', 'k esc'], Wm, Final);
  Check(#$D3#$D4#$C1#$CE' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C9#$D7#$D3#$D1'', (Wm.Count = 3) and (Wm.MenuSel = -1) and (Wm.Win[2].X = 22));
  RunScript(#$CD#$C5#$CE#$C0' '#$CE#$C1#$C4' '#$D2#$CF#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$C9#$CD' '#$D7#$A6#$CB#$CE#$CF#$CD'', ['k super+up', 'k f10', 'k right', 'k esc', 'k super+up'], Wm, Final);
  Check(#$D7#$A6#$CB#$CE#$CF' '#$D7#$A6#$C4#$CE#$CF#$D7#$CC#$C5#$CE#$CF' '#$D0#$A6#$D3#$CC#$D1' '#$CD#$C5#$CE#$C0'', not Wm.Win[2].Maxed);
  RunScript(#$DA#$C1#$CB#$D2#$C9#$D4#$C9' '#$D7#$D3#$C5' '#$CB#$CC#$C1#$D7#$A6#$DB#$C5#$C0'', ['k alt+f4', 'k alt+f4', 'k alt+f4', 'k alt+f4', 'k alt+tab', 'k super+up'], Wm, Final);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$C5#$CB#$D2#$C1#$CE' '#$D0#$C5#$D2#$C5#$D6#$C9#$D7#$C1#$A4' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6'', Wm.Count = 0);
  RunScript(#$DA#$CD#$A6#$DB#$C1#$CE#$C9#$CA' '#$D3#$C5#$C1#$CE#$D3'',
    ['m 30 47', 'd', 'm 50 30', 'u', 'k alt+tab', 'k super+up', 'k f10', 'k right', 'm 104 5', 'd', 'u',
     'k alt+f4', 'k alt+tab'], Wm, Final);
  Check(#$DA#$CD#$A6#$DB#$C1#$CE#$C9#$CA' '#$D3#$C5#$C1#$CE#$D3' '#$C4#$C1#$D7' '#$CF#$DE#$A6#$CB#$D5#$D7#$C1#$CE#$C9#$CA' '#$D3#$D4#$C1#$CE'', (Wm.Count = 2) and (Wm.MenuSel = -1));
  Err := ReplayLine(Wm, Final, K, Key, 'k ctrl+'#$DD'');
  Check(#$C8#$C9#$C2#$CE#$C1' '#$CB#$CC#$C1#$D7#$A6#$DB#$C1' '#$D7' '#$D6#$D5#$D2#$CE#$C1#$CC#$A6' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Err <> '');
end;

procedure ShowcaseSelfTest;
var
  Wm: TWm;
  Final: TFrame;
begin
  ShowMode := True;
  RunScript(#$D0#$CF#$CB#$C1#$DA': '#$D0#$CF#$DE#$C1#$D4#$CB#$CF#$D7#$C9#$CA' '#$CB#$C1#$C4#$D2'', [], Wm, Final);
  Check(#$D0#$CF#$CB#$C1#$DA': '#$D4#$D2#$C9' '#$D7#$A6#$CB#$CE#$C1' '#$DA' '#$CE#$C1#$DA#$D7#$C1#$CD#$C9'', (Wm.Count = 3) and (Wm.Win[2].Title = #$F0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5'') and (Wm.MenuName[0] = #$E6#$C1#$CA#$CC''));
  RunScript(#$D0#$CF#$CB#$C1#$DA': '#$D0#$C5#$D2#$C5#$D4#$D1#$C7#$D5#$D7#$C1#$CE#$CE#$D1' '#$DA#$C1' '#$CE#$C1#$DA#$D7#$D5'', ['m 200 26', 'd', 'm 240 60', 'u'], Wm, Final);
  Check(#$D0#$CF#$CB#$C1#$DA': '#$D7#$A6#$CB#$CE#$CF' '#$DA#$D3#$D5#$CE#$D5#$CC#$CF#$D3#$D8' '#$CE#$C1' (+40,+34)', (Wm.Win[2].X = 200) and (Wm.Win[2].Y = 56));
  RunScript(#$D0#$CF#$CB#$C1#$DA': '#$D2#$CF#$DA#$C7#$CF#$D2#$D4#$C1#$CE#$CE#$D1', '#$CE#$C1#$DA#$D7#$C1' '#$D5' '#$D3#$D4#$D2#$A6#$DE#$C3#$A6'', ['m 284 26', 'd', 'u'], Wm, Final);
  Check(#$D0#$CF#$CB#$C1#$DA': '#$D7#$A6#$CB#$CE#$CF' '#$D2#$CF#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$CF'', Wm.Win[2].Maxed);
  RunScript(#$D0#$CF#$CB#$C1#$DA': '#$DA#$C7#$CF#$D2#$D4#$C1#$CE#$CE#$D1' '#$CA' '#$D3#$D0#$CC#$C9#$D7#$C1#$CE#$CE#$D1' '#$C4#$CF#$CB#$C1'',
    ['m 276 26', 'd', 'u', 'm 160 539', 'm 38 532', 'd', 'u'], Wm, Final);
  Check(#$D0#$CF#$CB#$C1#$DA': '#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$C5' '#$D7#$A6#$CB#$CE#$CF' '#$D0#$CF#$D7#$C5#$D2#$CE#$D5#$D4#$CF' '#$DA' '#$D0#$CC#$C9#$D4#$CB#$C9'', (not Wm.Win[2].Minimized) and (Wm.Win[2].Id = 3) and Wm.DockOpen);
  RunScript(#$D0#$CF#$CB#$C1#$DA': '#$CD#$C5#$CE#$C0' '#$DA' '#$D4#$C5#$CB#$D3#$D4#$CF#$CD'', ['k f10', 'k right'], Wm, Final);
  Check(#$D0#$CF#$CB#$C1#$DA': '#$D7#$C9#$C2#$D2#$C1#$CE#$CF' '#$C4#$D2#$D5#$C7#$C9#$CA' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB'', Wm.MenuSel = 1);
  RunScript(#$D0#$CF#$CB#$C1#$DA': '#$D5#$D3#$C5' '#$D2#$C1#$DA#$CF#$CD'',
    ['m 284 26', 'd', 'u', 'k f10', 'k right', 'k super', 'm 100 532', 'd', 'u', 'k super', 'k esc'], Wm, Final);
  Check(#$D0#$CF#$CB#$C1#$DA': '#$DA#$CD#$A6#$DB#$C1#$CE#$C9#$CA' '#$D3#$C5#$C1#$CE#$D3' '#$DA#$C1#$D7#$C5#$D2#$DB#$C9#$D7#$D3#$D1'', Wm.MenuSel = -1);
  RunScript(#$D0#$CF#$CB#$C1#$DA': alt+tab '#$A6' '#$CE#$C1#$D7#$C5#$C4#$C5#$CE#$CE#$D1' '#$CE#$C1' '#$C4#$CF#$CB'',
    ['k alt+tab', 'k alt+tab', 'm 60 532', 'm 60 539'], Wm, Final);
  Check(#$D0#$CF#$CB#$C1#$DA': '#$D0#$CF#$D2#$D1#$C4#$CF#$CB' '#$D7#$A6#$CB#$CF#$CE' '#$DA#$CD#$A6#$CE#$C9#$D7#$D3#$D1' '#$CA' '#$C4#$CF#$CB' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$CF'', (Wm.Win[2].Id = 2) and Wm.DockOpen);
  ShowMode := False;
end;

procedure MenuSelfTest;
var
  Wm, W0: TWm;
  Final, F0: TFrame;
  XF, XP, XV, YI: LongInt;
  R: TRect;
  function P(A: LongInt): string;
  begin
    Result := IntToStr(A);
  end;
begin
  ShowMode := True;
  BuildShowcase(W0, F0);
  XF := MenuTitleX(W0, 0) + 4;
  XP := MenuTitleX(W0, 1) + 4;
  XV := MenuTitleX(W0, 2) + 4;
  YI := MenuBarH + 2 + 5;   { середина першого пункту }
  R := DropRect(W0);
  Check(#$CD#$C5#$CE#$C0': '#$C4#$CF#$D7#$C7#$A6' '#$CB#$C9#$D2#$C9#$CC#$C9#$DE#$CE#$A6' '#$D2#$D1#$C4#$CB#$C9' '#$CE#$C5' '#$CF#$C2#$D2#$A6#$DA#$C1#$C0#$D4#$D8#$D3#$D1' ('#$CC#$A6#$CD#$A6#$D4' '#$D5' '#$C2#$C1#$CA#$D4#$C1#$C8')',
        (W0.MenuItems[2, 1].Text = #$EE#$C1#$D3#$D4#$D5#$D0#$CE#$C5' '#$D7#$A6#$CB#$CE#$CF'') and (Length(W0.MenuItems[2, 1].Text) = 27));
  W0.Win[0].Title := #$E4#$D5#$D6#$C5' '#$C4#$CF#$D7#$C7#$C1' '#$CE#$C1#$DA#$D7#$C1' '#$D7#$A6#$CB#$CE#$C1' '#$C4#$CC#$D1' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$CD#$C5#$D6'';
  Check(#$CD#$C5#$CE#$C0': '#$CE#$C1#$DA#$D7#$C1' '#$D7#$A6#$CB#$CE#$C1' '#$CE#$C1' 40 '#$CC#$A6#$D4#$C5#$D2' '#$C3#$A6#$CC#$C1'', W0.Win[0].Title = #$E4#$D5#$D6#$C5' '#$C4#$CF#$D7#$C7#$C1' '#$CE#$C1#$DA#$D7#$C1' '#$D7#$A6#$CB#$CE#$C1' '#$C4#$CC#$D1' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$CD#$C5#$D6'');
  Check(#$CD#$C5#$CE#$C0': '#$DA#$C1#$CB#$D2#$C9#$D4#$C9#$CA' '#$D3#$D0#$C9#$D3#$CF#$CB' '#$CD#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D0#$D2#$D1#$CD#$CF#$CB#$D5#$D4#$CE#$C9#$CB'', (R.R = R.L) or (R.B = R.T));

  RunScript(#$CD#$C5#$CE#$C0': F10 '#$A6' v '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$C0#$D4#$D8' '#$D3#$D0#$C9#$D3#$CF#$CB'', ['k f10', 'k down'], Wm, Final);
  Check(#$CD#$C5#$CE#$C0': '#$D3#$D0#$C9#$D3#$CF#$CB' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$CF' '#$CE#$C1' '#$D0#$C5#$D2#$DB#$CF#$CD#$D5' '#$D0#$D5#$CE#$CB#$D4#$A6'', Wm.MenuOpen and (Wm.MenuSel = 0) and (Wm.MenuItem = 0));
  R := DropRect(Wm);
  Check(#$CD#$C5#$CE#$C0': '#$D3#$D0#$C9#$D3#$CF#$CB' '#$D0#$A6#$C4' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CB#$CF#$CD', '#$D4#$A6#$CE#$D8' '#$D7#$C9#$C8#$CF#$C4#$C9#$D4#$D8' '#$CE#$C1' 2 '#$D0#$A6#$CB#$D3#$C5#$CC#$A6'', (R.T = MenuBarH) and (R.R - R.L > 40));
  RunScript(#$CD#$C5#$CE#$C0': Enter '#$D7#$C9#$CB#$CF#$CE#$D5#$A4' "'#$FA#$C1#$CB#$D2#$C9#$D4#$C9' '#$D7#$A6#$CB#$CE#$CF'"', ['k f10', 'k down', 'k enter'], Wm, Final);
  Check(#$CD#$C5#$CE#$C0': '#$D7#$A6#$CB#$CE#$CF' '#$DA#$C1#$CB#$D2#$C9#$D4#$CF', '#$CD#$C5#$CE#$C0' '#$DA#$C1#$CB#$D2#$C9#$D4#$C5'', (Wm.Count = 2) and (Wm.MenuSel = -1) and (not Wm.MenuOpen));
  RunScript(#$CD#$C5#$CE#$C0': v '#$D0#$D2#$CF#$D0#$D5#$D3#$CB#$C1#$A4' '#$D2#$CF#$DA#$C4#$A6#$CC#$C0#$D7#$C1#$DE' '#$A6' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C9#$CA' '#$D0#$D5#$CE#$CB#$D4'', ['k f10', 'k down', 'k down', 'k down'], Wm, Final);
  Check(#$CD#$C5#$CE#$C0': '#$CC#$C9#$DB#$C9#$D7#$D3#$D1' '#$A4#$C4#$C9#$CE#$C9#$CA' '#$D0#$D2#$C9#$C4#$C1#$D4#$CE#$C9#$CA' '#$D0#$D5#$CE#$CB#$D4'', Wm.MenuItem = 0);
  RunScript(#$CD#$C5#$CE#$C0': '#$D5' "'#$F0#$D2#$C1#$D7#$C3#$A6'" '#$D5#$D3#$A6' '#$D0#$D5#$CE#$CB#$D4#$C9' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$A6'', ['k f10', 'k right', 'k down', 'k enter'], Wm, Final);
  Check(#$CD#$C5#$CE#$C0': '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D7#$C9#$C2#$D2#$C1#$CE#$CF', '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D7#$C9#$CB#$CF#$CE#$C1#$CE#$CF', '#$D3#$D0#$C9#$D3#$CF#$CB' '#$CC#$C9#$DB#$C9#$D7#$D3#$D1'', Wm.MenuOpen and (Wm.MenuItem = -1) and (Wm.Count = 3));
  RunScript(#$CD#$C5#$CE#$C0': vv Enter '#$D5' "'#$F7#$A6#$CB#$CE#$A6'" '#$C4#$C1#$A4' '#$CE#$C1#$D3#$D4#$D5#$D0#$CE#$C5' '#$D7#$A6#$CB#$CE#$CF'',
    ['k f10', 'k right', 'k right', 'k down', 'k down', 'k enter'], Wm, Final);
  Check(#$CD#$C5#$CE#$C0': '#$D0#$C5#$D2#$C5#$C4#$CE#$A4' '#$D7#$A6#$CB#$CE#$CF' '#$DA#$CD#$A6#$CE#$C9#$CC#$CF#$D3#$D8'', (Wm.Win[2].Id <> 3) and (Wm.MenuSel = -1));
  RunScript(#$CD#$C5#$CE#$C0': ^ '#$DA' '#$D0#$C5#$D2#$DB#$CF#$C7#$CF' '#$CA#$C4#$C5' '#$CE#$C1' '#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$D0#$D2#$C9#$C4#$C1#$D4#$CE#$C9#$CA', Enter '#$CA#$CF#$C7#$CF' '#$D7#$C9#$CB#$CF#$CE#$D5#$A4'',
    ['k f10', 'k right', 'k right', 'k down', 'k up', 'k enter'], Wm, Final);
  Check(#$CD#$C5#$CE#$C0': '#$C4#$CF#$CB' '#$DA#$C1#$CB#$D2#$A6#$D0#$CC#$C5#$CE#$CF' '#$D0#$D5#$CE#$CB#$D4#$CF#$CD' "'#$E4#$CF#$CB'"', Wm.DockPinned);
  RunScript(#$CD#$C5#$CE#$C0': Esc '#$D3#$D0#$C5#$D2#$DB#$D5' '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$D3#$D0#$C9#$D3#$CF#$CB'', ['k f10', 'k down', 'k esc'], Wm, Final);
  Check(#$CD#$C5#$CE#$C0': '#$D3#$D0#$C9#$D3#$CF#$CB' '#$DA#$C1#$CB#$D2#$C9#$D4#$CF', '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$CC#$C9#$DB#$C9#$D7#$D3#$D1'', (not Wm.MenuOpen) and (Wm.MenuSel = 0));
  RunScript(#$CD#$C5#$CE#$C0': '#$C4#$D2#$D5#$C7#$C9#$CA' Esc '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$CD#$C5#$CE#$C0'', ['k f10', 'k down', 'k esc', 'k esc'], Wm, Final);
  Check(#$CD#$C5#$CE#$C0': '#$D5#$D3#$C5' '#$DA#$C1#$CB#$D2#$C9#$D4#$CF'', (Wm.MenuSel = -1) and (not Wm.MenuOpen));
  RunScript(#$CD#$C5#$CE#$C0': -> '#$D0#$D2#$C9' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$CF#$CD#$D5' '#$D3#$D0#$C9#$D3#$CB#$D5' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$D3#$D5#$D3#$A6#$C4#$CE#$A6#$CA'', ['k f10', 'k down', 'k right'], Wm, Final);
  Check(#$CD#$C5#$CE#$C0': '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$CF' "'#$F0#$D2#$C1#$D7#$CB#$C1'"', Wm.MenuOpen and (Wm.MenuSel = 1) and (Wm.MenuItem = -1));
  RunScript(#$CD#$C5#$CE#$C0': Enter '#$CE#$C1' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CB#$D5' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$D3#$D0#$C9#$D3#$CF#$CB'', ['k f10', 'k enter'], Wm, Final);
  Check(#$CD#$C5#$CE#$C0': '#$D3#$D0#$C9#$D3#$CF#$CB' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$CF' Enter-'#$CF#$CD'', Wm.MenuOpen and (Wm.MenuItem = 0));

  RunScript(#$CD#$C5#$CE#$C0': '#$CB#$CC#$A6#$CB' '#$D0#$CF' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CB#$D5' "'#$F7#$A6#$CB#$CE#$CF'"', ['m ' + P(XV) + ' 4', 'd', 'u'], Wm, Final);
  Check(#$CD#$C5#$CE#$C0': '#$D3#$D0#$C9#$D3#$CF#$CB' "'#$F7#$A6#$CB#$CE#$C1'" '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$CF' '#$CD#$C9#$DB#$C5#$C0'', Wm.MenuOpen and (Wm.MenuSel = 2));
  RunScript(#$CD#$C5#$CE#$C0': '#$CE#$C1#$D7#$C5#$C4#$C5#$CE#$CE#$D1' '#$D7#$C9#$C4#$A6#$CC#$D1#$A4' '#$D0#$D5#$CE#$CB#$D4'', ['m ' + P(XV) + ' 4', 'd', 'u', 'm ' + P(XV + 6) + ' ' + P(YI + 11)], Wm, Final);
  Check(#$CD#$C5#$CE#$C0': '#$D7#$C9#$C4#$A6#$CC#$C5#$CE#$CF' '#$C4#$D2#$D5#$C7#$C9#$CA' '#$D0#$D5#$CE#$CB#$D4'', Wm.MenuItem = 1);
  RunScript(#$CD#$C5#$CE#$C0': '#$CE#$C1#$D7#$C5#$C4#$C5#$CE#$CE#$D1' '#$CE#$C1' '#$D2#$CF#$DA#$C4#$A6#$CC#$C0#$D7#$C1#$DE' '#$DA#$CE#$A6#$CD#$C1#$A4' '#$D7#$C9#$C4#$A6#$CC#$C5#$CE#$CE#$D1'',
    ['m ' + P(XV) + ' 4', 'd', 'u', 'm ' + P(XV + 6) + ' ' + P(YI + 11), 'm ' + P(XV + 6) + ' ' + P(YI + 22)], Wm, Final);
  Check(#$CD#$C5#$CE#$C0': '#$CE#$C1' '#$D2#$CF#$DA#$C4#$A6#$CC#$C0#$D7#$C1#$DE#$A6' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D7#$C9#$C4#$A6#$CC#$C5#$CE#$CF'', Wm.MenuItem = -1);
  RunScript(#$CD#$C5#$CE#$C0': '#$CB#$CC#$A6#$CB' '#$D0#$CF' '#$D0#$D5#$CE#$CB#$D4#$D5' '#$D7#$C9#$CB#$CF#$CE#$D5#$A4' '#$CB#$CF#$CD#$C1#$CE#$C4#$D5'',
    ['m ' + P(XV) + ' 4', 'd', 'u', 'm ' + P(XV + 6) + ' ' + P(YI + 11), 'd', 'u'], Wm, Final);
  Check(#$CD#$C5#$CE#$C0': "'#$EE#$C1#$D3#$D4#$D5#$D0#$CE#$C5' '#$D7#$A6#$CB#$CE#$CF'" '#$D7#$C9#$CB#$CF#$CE#$C1#$CE#$CF' '#$CA' '#$CD#$C5#$CE#$C0' '#$DA#$C1#$CB#$D2#$C9#$D4#$CF'', (Wm.Win[2].Id <> 3) and (Wm.MenuSel = -1));
  RunScript(#$CD#$C5#$CE#$C0': '#$CB#$CC#$A6#$CB' '#$D0#$CF' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF#$CD#$D5' '#$D0#$D5#$CE#$CB#$D4#$D5' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D2#$CF#$C2#$C9#$D4#$D8'',
    ['m ' + P(XP) + ' 4', 'd', 'u', 'm ' + P(XP + 6) + ' ' + P(YI), 'd', 'u'], Wm, Final);
  Check(#$CD#$C5#$CE#$C0': '#$D3#$D0#$C9#$D3#$CF#$CB' '#$CC#$C9#$DB#$C9#$D7#$D3#$D1' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$C9#$CD', '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C9#$CC#$CF#$D3#$D8'', Wm.MenuOpen and (Wm.MenuSel = 1) and (Wm.Count = 3));
  RunScript(#$CD#$C5#$CE#$C0': '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C9#$CA' '#$CB#$CC#$A6#$CB' '#$D0#$CF' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CB#$D5' '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4'',
    ['m ' + P(XV) + ' 4', 'd', 'u', 'd', 'u'], Wm, Final);
  Check(#$CD#$C5#$CE#$C0': '#$DA#$C1#$CB#$D2#$C9#$D4#$CF' '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C9#$CD' '#$CB#$CC#$A6#$CB#$CF#$CD'', (Wm.MenuSel = -1) and (not Wm.MenuOpen));
  RunScript(#$CD#$C5#$CE#$C0': '#$CB#$CC#$A6#$CB' '#$D0#$CF' '#$D7#$A6#$CB#$CE#$D5' '#$D0#$CF#$DA#$C1' '#$D3#$D0#$C9#$D3#$CB#$CF#$CD' '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$A6' '#$C4#$CF#$C8#$CF#$C4#$C9#$D4#$D8' '#$C4#$CF' '#$D7#$A6#$CB#$CE#$C1'',
    ['m ' + P(XV) + ' 4', 'd', 'u', 'm 40 50', 'd', 'u'], Wm, Final);
  Check(#$CD#$C5#$CE#$C0': '#$DA#$C1#$CB#$D2#$C9#$D4#$CF', "'#$EE#$CF#$D4#$C1#$D4#$CB#$C9'" '#$D0#$A6#$C4#$CE#$D1#$D4#$CF'', (Wm.MenuSel = -1) and (Wm.Win[2].Id = 1));
  RunScript(#$CD#$C5#$CE#$C0': '#$CE#$C1#$D7#$C5#$C4#$C5#$CE#$CE#$D1' '#$CE#$C1' '#$D3#$D5#$D3#$A6#$C4#$CE#$A6#$CA' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$D0#$C5#$D2#$C5#$CD#$C9#$CB#$C1#$A4' '#$D3#$D0#$C9#$D3#$CF#$CB'',
    ['m ' + P(XV) + ' 4', 'd', 'u', 'm ' + P(XF) + ' 4'], Wm, Final);
  Check(#$CD#$C5#$CE#$C0': '#$D4#$C5#$D0#$C5#$D2' "'#$E6#$C1#$CA#$CC'"', Wm.MenuOpen and (Wm.MenuSel = 0));
  RunScript(#$CD#$C5#$CE#$C0': "'#$FA#$C1#$CB#$D2#$C9#$D4#$C9' '#$D7#$A6#$CB#$CE#$CF'" '#$CD#$C9#$DB#$C5#$C0'',
    ['m ' + P(XF) + ' 4', 'd', 'u', 'm ' + P(XF + 6) + ' ' + P(YI), 'd', 'u'], Wm, Final);
  Check(#$CD#$C5#$CE#$C0': '#$D7#$A6#$CB#$CE#$CF' '#$DA#$C1#$CB#$D2#$C9#$D4#$CF' '#$CD#$C9#$DB#$C5#$C0'', (Wm.Count = 2) and (Wm.MenuSel = -1));
  RunScript(#$CD#$C5#$CE#$C0': '#$D3#$D0#$C9#$D3#$CF#$CB' '#$D0#$CF#$D7#$C5#$D2#$C8' '#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$CF#$C7#$CF' '#$C4#$CF#$CB#$C1'',
    ['k super', 'm ' + P(XV) + ' 4', 'd', 'u', 'k down'], Wm, Final);
  RunScript(#$CD#$C5#$CE#$C0': '#$D3#$D0#$C9#$D3#$CF#$CB' '#$CE#$C1#$C4' '#$D2#$CF#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$C9#$CD' '#$D7#$A6#$CB#$CE#$CF#$CD'',
    ['k super+up', 'k f10', 'k right', 'k right', 'k down'], Wm, Final);
  Check(#$CD#$C5#$CE#$C0': '#$D2#$CF#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$C5' '#$D7#$A6#$CB#$CE#$CF' '#$D0#$A6#$C4' '#$D3#$D0#$C9#$D3#$CB#$CF#$CD'', Wm.Win[2].Maxed and Wm.MenuOpen);
  RunScript(#$CD#$C5#$CE#$C0': '#$D3#$D0#$C9#$D3#$CF#$CB' '#$D0#$A6#$C4' '#$DE#$C1#$D3' '#$D0#$C5#$D2#$C5#$D4#$D1#$C7#$D5#$D7#$C1#$CE#$CE#$D1' '#$D7#$A6#$CB#$CE#$C1' '#$CE#$C5' '#$CC#$C1#$CD#$C1#$A4' '#$D0#$C5#$D2#$C5#$CD#$C1#$CC#$D8#$CF#$D7#$D5#$D7#$C1#$CE#$CE#$D1'',
    ['m 40 24', 'd', 'k f10', 'k down', 'm 80 70', 'u'], Wm, Final);
  RunScript(#$D7#$C9#$C8#$A6#$C4': ctrl+q '#$C2#$A6#$CC#$D8#$DB#$C5' '#$CE#$C5' '#$D7#$C9#$C8#$CF#$C4#$C9#$D4#$D8'', ['k ctrl+q'], Wm, Final);
  Check(#$D7#$C9#$C8#$A6#$C4': ctrl+q '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D2#$CF#$C2#$C9#$D4#$D8', '#$D7#$A6#$CB#$CE#$C1' '#$CE#$C1' '#$CD#$A6#$D3#$C3#$A6'', (not Wm.QuitRequested) and (Wm.Count = 3));
  RunScript(#$D7#$C9#$C8#$A6#$C4': '#$DA' '#$D7#$A6#$CB#$CE#$C1' "'#$F5#$D7#$C1#$C7#$C1'"', ['k ctrl+alt+del', 'k shift+tab', 'k enter'], Wm, Final);
  Check(#$D7#$C9#$C8#$A6#$C4': '#$D0#$D2#$C1#$D0#$CF#$D2' '#$D7#$C9#$D3#$D4#$C1#$D7#$CC#$C5#$CE#$CF', '#$D7#$A6#$CB#$CE#$C1' '#$CE#$C1' '#$CD#$A6#$D3#$C3#$A6'', Wm.QuitRequested and (Wm.Count = 3));
  RunScript(#$D7#$C9#$C8#$A6#$C4': '#$E6#$C1#$CA#$CC' -> '#$F7#$C9#$CA#$D4#$C9' '#$DA' '#$CB#$CC#$C1#$D7#$A6#$C1#$D4#$D5#$D2#$C9'', ['k f10', 'k down', 'k down'], Wm, Final);
  Check(#$D7#$C9#$C8#$A6#$C4': '#$D0#$D5#$CE#$CB#$D4' "'#$F7#$C9#$CA#$D4#$C9'" '#$D7#$C9#$C2#$C9#$D2#$C1#$A4#$D4#$D8#$D3#$D1' ('#$C2#$A6#$CC#$D8#$DB#$C5' '#$CE#$C5' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C9#$CA')', Wm.MenuItem = 2);
  RunScript(#$D7#$C9#$C8#$A6#$C4': Enter '#$CE#$C1' "'#$F7#$C9#$CA#$D4#$C9'"', ['k f10', 'k down', 'k down', 'k enter'], Wm, Final);
  Check(#$D7#$C9#$C8#$A6#$C4': '#$CD#$C5#$CE#$C0' '#$D7#$C9#$CB#$CF#$CE#$C1#$CC#$CF' '#$CB#$CF#$CD#$C1#$CE#$C4#$D5', '#$CD#$C5#$CE#$C0' '#$DA#$C1#$CB#$D2#$C9#$D4#$C5'', Wm.QuitRequested and (Wm.MenuSel = -1));
  RunScript(#$D7#$C9#$C8#$A6#$C4': '#$CD#$C9#$DB#$C5#$C0'', ['m ' + P(XF) + ' 4', 'd', 'u', 'm ' + P(XF + 6) + ' ' + P(YI + 22), 'd', 'u'], Wm, Final);
  Check(#$D7#$C9#$C8#$A6#$C4': '#$CB#$CC#$A6#$CB' '#$D0#$CF' "'#$F7#$C9#$CA#$D4#$C9'"', Wm.QuitRequested);
  RunScript(#$C2#$C5#$DA' '#$CB#$CF#$CD#$C1#$CE#$C4#$C9' '#$D7#$C9#$C8#$A6#$C4' '#$CE#$C5' '#$D0#$D2#$CF#$D3#$C9#$D4#$D8'', ['k f10', 'k down', 'k esc'], Wm, Final);
  Check(#$D7#$C9#$C8#$A6#$C4': '#$DA#$C1' '#$DA#$C1#$CD#$CF#$D7#$DE#$D5#$D7#$C1#$CE#$CE#$D1#$CD' '#$D0#$D2#$C1#$D0#$CF#$D2#$C1' '#$CE#$C5#$CD#$C1#$A4'', not Wm.QuitRequested);
  ShowMode := False;
end;

procedure AppMenuSelfTest;
var
  Wm: TWm;
  Final: TFrame;
  App, Cmd: LongInt;
begin
  ShowMode := True;
  RunScript(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9': '#$CE#$C1' '#$D3#$D4#$C1#$D2#$D4#$A6' '#$C1#$CB#$D4#$C9#$D7#$CE#$C1' "'#$F0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5'", '#$A7#$A7' '#$CD#$C5#$CE#$C0' '#$DA' "'#$F0#$D2#$C1#$D7#$CB#$CF#$C0'"', [], Wm, Final);
  Check(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9': '#$C1#$CB#$D4#$C9#$D7#$CE#$C1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' 3 '#$A6' '#$A7#$A7' '#$CD#$C5#$CE#$C0'', (ActiveApp(Wm) = 3) and (Wm.MenuApp = 3) and (Wm.MenuName[1] = #$F0#$D2#$C1#$D7#$CB#$C1''));
  RunScript(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9': '#$CB#$CC#$A6#$CB' '#$D0#$CF' "'#$F6#$D5#$D2#$CE#$C1#$CC#$D5'" '#$CD#$A6#$CE#$D1#$A4' '#$CD#$C5#$CE#$C0' '#$CE#$C1' '#$CA#$CF#$C7#$CF'', ['m 110 120', 'd', 'u'], Wm, Final);
  Check(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9': '#$CD#$C5#$CE#$C0' '#$F6#$D5#$D2#$CE#$C1#$CC#$D5' '#$C2#$C5#$DA' "'#$F0#$D2#$C1#$D7#$CB#$C9'", "'#$F7#$A6#$CB#$CE#$CF'" '#$DA#$D3#$D5#$CE#$D5#$CC#$CF#$D3#$D8' '#$CE#$C1' '#$C4#$D2#$D5#$C7#$C5' '#$CD#$A6#$D3#$C3#$C5'', (Wm.MenuApp = 2) and (Wm.MenuName[1] = #$F7#$A6#$CB#$CE#$CF'') and (Wm.MenuName[2] = '') and (MenuTitleCount(Wm) = 2));
  Check(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9': '#$D5' "'#$E6#$C1#$CA#$CC#$A6'" '#$F6#$D5#$D2#$CE#$C1#$CC#$D5' '#$D0#$D5#$CE#$CB#$D4' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9'', (Wm.MenuItems[0, 0].Text = #$EF#$DE#$C9#$D3#$D4#$C9#$D4#$C9' '#$D6#$D5#$D2#$CE#$C1#$CC'') and (Wm.MenuItems[0, 0].Cmd = CmdAppBase + 1));
  RunScript(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9': '#$D0#$D5#$CE#$CB#$D4' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$A6#$C4#$C5' '#$A7#$CA' '#$D5' '#$DE#$C5#$D2#$C7#$D5', '#$C1' '#$CE#$C5' '#$D3#$C9#$D3#$D4#$C5#$CD#$A6'', ['m 110 120', 'd', 'u', 'k f10', 'k down', 'k enter'], Wm, Final);
  Check(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9': '#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$D7' '#$DE#$C5#$D2#$DA#$A6' '#$D7#$A6#$C4' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' 2',
        WmTakeAppCmd(Wm, App, Cmd) and (App = 2) and (Cmd = CmdAppBase + 1) and (Wm.AppCmdN = 0) and (not Wm.QuitRequested));
  Check(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9': '#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$DE#$C5#$D2#$C7#$C1' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$C4#$C1#$A4'', not WmTakeAppCmd(Wm, App, Cmd));
  RunScript(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9': '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$C9#$CA' '#$D3#$D0#$C9#$D3#$CF#$CB' '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1' '#$D0#$D2#$C9' '#$DA#$CD#$A6#$CE#$A6' '#$C1#$CB#$D4#$C9#$D7#$CE#$CF#$A7' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9'',
    ['k f10', 'k down', 'k right', 'k down', 'k enter'], Wm, Final);
  RunScript(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9': alt+tab, '#$CB#$CF#$CC#$C9' '#$D3#$D0#$C9#$D3#$CF#$CB' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$CF', '#$CC#$C9#$DB#$C1#$A4' '#$CD#$C5#$CE#$C0' '#$C3#$A6#$CC#$C9#$CD'',
    ['k f10', 'k down', 'k alt+tab'], Wm, Final);
  Check(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9': '#$D0#$A6#$D3#$CC#$D1' alt+tab '#$CD#$C5#$CE#$C0' '#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$C1#$A4' '#$C1#$CB#$D4#$C9#$D7#$CE#$A6#$CA' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$A6'', Wm.MenuApp = ActiveApp(Wm));
  RunScript(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9': '#$C2#$C5#$DA' '#$D7#$A6#$CB#$CF#$CE' '#$CD#$C5#$CE#$C0' '#$D3#$D4#$CF#$CC#$C1'', ['k alt+f4', 'k alt+f4', 'k alt+f4'], Wm, Final);
  Check(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9': '#$D3#$D4#$A6#$CC' '#$CD#$C1#$A4' '#$CC#$C9#$DB#$C5' "'#$E6#$C1#$CA#$CC'" '#$A6' "'#$F7#$A6#$CB#$CE#$CF'"',
        (Wm.Count = 0) and (Wm.MenuApp = 0) and (Wm.MenuName[0] = #$E6#$C1#$CA#$CC'') and (Wm.MenuName[1] = #$F7#$A6#$CB#$CE#$CF'') and (Wm.MenuName[2] = '') and (Wm.MenuCount[0] = 4));
  RunScript(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9': '#$CB#$CC#$A6#$CB' '#$D0#$CF' "'#$EE#$CF#$D4#$C1#$D4#$CB#$C1#$C8'" '#$CD#$A6#$CE#$D1#$A4' '#$CD#$C5#$CE#$C0' '#$CE#$C1' '#$A7#$C8#$CE#$A4'', ['m 30 60', 'd', 'u'], Wm, Final);
  Check(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9': '#$D0#$A6#$D3#$CC#$D1' '#$CB#$CC#$A6#$CB#$D5' '#$D0#$CF' "'#$EE#$CF#$D4#$C1#$D4#$CB#$C1#$C8'" '#$CD#$C5#$CE#$C0' '#$EE#$CF#$D4#$C1#$D4#$CF#$CB'', Wm.MenuApp = 1);
  ShowMode := False;
end;

var
  GTest: TCellGrid;

{ Кадр у справжн╕х п╕кселях (Scale > 1): лог╕чн╕ розм╕ри т╕ сам╕, малювання по частинах да╓
  той самий кадр, що й повне. }
procedure ScaleSelfTest;
var
  Wm: TWm;
  F, G, H: TFrame;
  D: TRegion;
  Mid: LongInt;
begin
  BuildShowcase(Wm, F);
  FrameInitScaled(G, ShowcaseWidth, ShowcaseHeight, 3);
  Check(#$CB#$C1#$C4#$D2' x3: '#$C6#$A6#$DA#$C9#$DE#$CE#$A6' '#$CA' '#$CC#$CF#$C7#$A6#$DE#$CE#$A6' '#$D2#$CF#$DA#$CD#$A6#$D2#$C9'',
        (G.Width = ShowcaseWidth * 3) and (FrameW(G) = ShowcaseWidth) and (FrameH(G) = ShowcaseHeight));
  WmPaintAll(Wm, G);
  Check(#$CB#$C1#$C4#$D2' x3: '#$DE#$CF#$D2#$CE#$A6' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6' '#$A4'', FrameGetPhys(G, 3, 3) or FrameGetPhys(G, 100, 14) or FrameGetPhys(G, 300, 300) or (Length(G.Bits) > 0));
  FrameInitScaled(H, ShowcaseWidth, ShowcaseHeight, 3);
  Mid := ShowcaseWidth div 2;
  SetLength(D, 0);
  RgnAddRect(D, MakeRect(0, 0, Mid, ShowcaseHeight));
  WmPaint(Wm, H, D);
  SetLength(D, 0);
  RgnAddRect(D, MakeRect(Mid, 0, ShowcaseWidth, ShowcaseHeight));
  WmPaint(Wm, H, D);
  Check(#$CB#$C1#$C4#$D2' x3: '#$D2#$C5#$C7#$A6#$CF#$CE#$C1#$CC#$D8#$CE#$C5' '#$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1' == '#$D0#$CF#$D7#$CE#$C5'', SameFrames(G, H));
  Check(#$CB#$C1#$C4#$D2' x3: '#$D0#$A6#$CB#$D3#$C5#$CC#$D8' '#$CC#$CF#$C7#$A6#$DE#$CE#$CF#$C7#$CF' '#$CB#$C1#$C4#$D2#$D5' = '#$C2#$CC#$CF#$CB' 3x3',
        FrameGet(G, 20, 30) = FrameGetPhys(G, 61, 91));
end;

{ Д╕алог з елемент╕в керування: фокус, текст, список, прапорець, кнопки, кл╕к, малювання у в╕кн╕. }
procedure DialogSelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Dlg: TDialog;
  D: TRegion;
begin
  BuildDialogScene(Wm, F, Dlg);
  Check(#$C4#$A6#$C1#$CC#$CF#$C7': '#$C6#$CF#$CB#$D5#$D3' '#$CE#$C1' '#$D0#$C5#$D2#$DB#$CF#$CD#$D5' '#$C5#$CC#$C5#$CD#$C5#$CE#$D4#$A6' ('#$D0#$CF#$CC#$C5')', (Dlg.Focus = 1) and (Dlg.Ctl[1].Kind = ckText));
  SetLength(D, 0);
  Check(#$C4#$A6#$C1#$CC#$CF#$C7': '#$CB#$CC#$C1#$D7#$A6#$DB#$C1' a '#$C4#$CF#$D0#$C9#$D3#$D5#$A4#$D4#$D8#$D3#$D1' '#$D7' '#$D0#$CF#$CC#$C5'', WmDialogKey(Wm, Ord('a'), 0, D) and
        (DlgFieldText(Dlg, 1) = #$EE#$CF#$D4#$C1#$D4#$CB#$C1'a'));
  Check(#$C4#$A6#$C1#$CC#$CF#$C7': Backspace '#$D7#$C9#$C4#$C1#$CC#$D1#$A4' '#$D3#$C9#$CD#$D7#$CF#$CC'', WmDialogKey(Wm, kBackspace, 0, D) and
        (DlgFieldText(Dlg, 1) = #$EE#$CF#$D4#$C1#$D4#$CB#$C1''));
  WmDialogKey(Wm, kBackspace, 0, D);
  Check(#$C4#$A6#$C1#$CC#$CF#$C7': Backspace '#$D7#$C9#$C4#$C1#$CC#$D1#$A4' '#$C3#$A6#$CC#$D5' '#$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$D5' '#$CC#$A6#$D4#$C5#$D2#$D5'', DlgFieldText(Dlg, 1) = #$EE#$CF#$D4#$C1#$D4#$CB'');
  Check(#$C4#$A6#$C1#$CC#$CF#$C7': '#$D0#$CF#$DB#$CB#$CF#$C4#$D6#$C5#$CE#$C1' '#$CF#$C2#$CC#$C1#$D3#$D4#$D8' '#$CE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$D1'', Length(D) > 0);
  WmDialogKey(Wm, kTab, 0, D);
  Check(#$C4#$A6#$C1#$CC#$CF#$C7': Tab '#$D0#$C5#$D2#$C5#$C8#$CF#$C4#$C9#$D4#$D8' '#$C4#$CF' '#$D3#$D0#$C9#$D3#$CB#$D5'', Dlg.Ctl[Dlg.Focus].Kind = ckList);
  WmDialogKey(Wm, kDown, 0, D);
  WmDialogKey(Wm, kDown, 0, D);
  Check(#$C4#$A6#$C1#$CC#$CF#$C7': '#$D3#$D4#$D2#$A6#$CC#$CB#$C9' '#$D2#$D5#$C8#$C1#$C0#$D4#$D8' '#$D7#$C9#$C2#$A6#$D2' '#$D5' '#$D3#$D0#$C9#$D3#$CB#$D5'', DlgListSel(Dlg, 3) = 2);
  WmDialogKey(Wm, kTab, 0, D);
  WmDialogKey(Wm, kSpace, 0, D);
  Check(#$C4#$A6#$C1#$CC#$CF#$C7': '#$D0#$D2#$CF#$D0#$D5#$D3#$CB' '#$D0#$C5#$D2#$C5#$CD#$C9#$CB#$C1#$A4' '#$D0#$D2#$C1#$D0#$CF#$D2#$C5#$C3#$D8'', DlgChecked(Dlg, 4));
  WmDialogKey(Wm, kTab, Ord(modShift), D);
  Check(#$C4#$A6#$C1#$CC#$CF#$C7': Shift+Tab '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$C6#$CF#$CB#$D5#$D3' '#$CE#$C1#$DA#$C1#$C4'', Dlg.Ctl[Dlg.Focus].Kind = ckList);
  Check(#$C4#$A6#$C1#$CC#$CF#$C7': Esc '#$C4#$C1#$A4' '#$CB#$CF#$CD#$C1#$CE#$C4#$D5' '#$D3#$CB#$C1#$D3#$D5#$D7#$C1#$CE#$CE#$D1'', WmDialogKey(Wm, kEsc, 0, D) and (DlgTakeResult(Dlg) = 2));
  Check(#$C4#$A6#$C1#$CC#$CF#$C7': '#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4' '#$DA#$C1#$C2#$C9#$D2#$C1#$A4#$D4#$D8#$D3#$D1' '#$CF#$C4#$C9#$CE' '#$D2#$C1#$DA'', DlgTakeResult(Dlg) = -1);
  Check(#$C4#$A6#$C1#$CC#$CF#$C7': Enter '#$CE#$C1#$D4#$C9#$D3#$CB#$C1#$A4' '#$CB#$CE#$CF#$D0#$CB#$D5' '#$DA#$C1' '#$DA#$C1#$CD#$CF#$D7#$DE#$D5#$D7#$C1#$CE#$CE#$D1#$CD'', WmDialogKey(Wm, kEnter, 0, D) and
        (DlgTakeResult(Dlg) = 1));
  { кл╕к: початок вм╕сту в╕кна (X+1, Y+TitleH) = (111, 70); кнопка "Скасувати" в (146,82) }
  Check(#$C4#$A6#$C1#$CC#$CF#$C7': '#$CB#$CC#$A6#$CB' '#$D0#$CF' '#$CB#$CE#$CF#$D0#$C3#$A6'', WmDialogClick(Wm, 111 + 160, 70 + 86, D) and (DlgTakeResult(Dlg) = 2));
  Check(#$C4#$A6#$C1#$CC#$CF#$C7': '#$CB#$CC#$A6#$CB' '#$D0#$CF' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$CD#$D5' '#$CD#$A6#$D3#$C3#$A6' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D2#$CF#$C2#$C9#$D4#$D8'', not WmDialogClick(Wm, 111 + 2, 70 + 98, D));
  { малювання у кадр╕ x3 зб╕га╓ться з повним перемалюванням по частинах }
  FrameInitScaled(G, ShowcaseWidth, ShowcaseHeight, 3);
  WmPaintAll(Wm, G);
  Check(#$C4#$A6#$C1#$CC#$CF#$C7': '#$D5' '#$CB#$C1#$C4#$D2#$A6' x3 '#$D7#$A6#$CB#$CE#$CF' '#$CD#$C1#$A4' '#$DE#$CF#$D2#$CE#$A6' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6'', FrameGetPhys(G, 111 * 3 + 40 * 3, (70 + 4) * 3));
end;

{ Ключове в╕кно окремо в╕д верхнього (╕дея Lisa): панель угор╕ не забира╓ клав╕ш╕ й меню. }
procedure KeyWindowSelfTest;
var
  Wm: TWm;
  D: TRegion;
  Under, Panel: LongInt;
begin
  WmInit(Wm, 200, 120);
  WmAdd(Wm, 10, 20, 80, 50, 2, #$EF#$D3#$CE#$CF#$D7#$CE#$C5'', 3);
  WmAdd(Wm, 60, 40, 60, 40, 2, #$F0#$C1#$CE#$C5#$CC#$D8'', 4);
  Under := Wm.Win[0].Id;
  Panel := Wm.Win[1].Id;
  SetLength(D, 0);
  Check(#$CB#$CC#$C0#$DE#$CF#$D7#$C5': '#$C2#$C5#$DA' '#$D0#$CF#$DA#$CE#$C1#$DE#$CF#$CB' '#$CB#$CC#$C0#$DE#$CF#$D7#$C5' '#$D7#$A6#$CB#$CE#$CF' '#$C3#$C5' '#$D7#$C5#$D2#$C8#$CE#$A4'',
        (KeyTop(Wm) = 1) and (KeyTop(Wm) = ActiveTop(Wm)) and (ActiveApp(Wm) = 4));
  WmSetNoKey(Wm, Panel, True, D);
  Check(#$CB#$CC#$C0#$DE#$CF#$D7#$C5': '#$D0#$C1#$CE#$C5#$CC#$D8' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA#$C7#$CF#$D2#$C9'', (ActiveTop(Wm) = 1) and (Wm.Win[1].Id = Panel));
  Check(#$CB#$CC#$C0#$DE#$CF#$D7#$C5': '#$CB#$CC#$C1#$D7#$A6#$DB#$A6' '#$CA' '#$CD#$C5#$CE#$C0' '#$D7' '#$CE#$C9#$D6#$DE#$CF#$C7#$CF' '#$D7#$A6#$CB#$CE#$C1'',
        (KeyTop(Wm) = 0) and (ActiveApp(Wm) = 3));
  Check(#$CB#$CC#$C0#$DE#$CF#$D7#$C5': '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CB#$C9' '#$CF#$C2#$CF#$C8' '#$D0#$C5#$D2#$C5#$CD#$C1#$CC#$D8#$CF#$D7#$C1#$CE#$CF'', Length(D) > 0);
  SetLength(D, 0);
  WmSetNoKey(Wm, Panel, True, D);
  Check(#$CB#$CC#$C0#$DE#$CF#$D7#$C5': '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C1' '#$D0#$CF#$DA#$CE#$C1#$DE#$CB#$C1' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D0#$CF#$DB#$CB#$CF#$C4#$D6#$D5#$A4'', Length(D) = 0);
  WmSetNoKey(Wm, Panel, False, D);
  Check(#$CB#$CC#$C0#$DE#$CF#$D7#$C5': '#$DA#$CE#$D1#$D4#$D4#$D1' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6' '#$D0#$C1#$CE#$C5#$CC#$A6'', (KeyTop(Wm) = 1) and (ActiveApp(Wm) = 4));
  WmSetNoKey(Wm, Panel, True, D);
  WmSetNoKey(Wm, Under, True, D);
  Check(#$CB#$CC#$C0#$DE#$CF#$D7#$C5': '#$CB#$CF#$CC#$C9' '#$D7#$D3#$A6' '#$C2#$C5#$DA' '#$CB#$CC#$C1#$D7#$A6#$DB', '#$CB#$CC#$C0#$DE#$CF#$D7#$CF#$C7#$CF' '#$CE#$C5#$CD#$C1'',
        (KeyTop(Wm) = -1) and (ActiveApp(Wm) = 0) and (ActiveTop(Wm) = 1));
end;

{ Зм╕на розм╕ру перетягуванням кута: меж╕, м╕н╕мум, пошкоджена область, д╕алоги не зм╕нюються. }
procedure ResizeSelfTest;
var
  Wm: TWm;
  D: TRegion;
  Dlg: TDialog;
begin
  WmInit(Wm, 200, 120);
  WmAdd(Wm, 20, 20, 80, 50, 2, #$F7#$A6#$CB#$CE#$CF'');
  SetLength(D, 0);
  WmPointerDown(Wm, 20 + 80 - 3, 20 + 50 - 3, D);
  Check(#$D2#$CF#$DA#$CD#$A6#$D2': '#$CB#$CC#$A6#$CB' '#$D5' '#$CB#$D5#$D4#$A6' '#$D0#$CF#$DE#$C9#$CE#$C1#$A4' '#$DA#$CD#$A6#$CE#$D5'', Wm.Resizing and not Wm.Dragging);
  WmPointerMove(Wm, 20 + 80 - 3 + 30, 20 + 50 - 3 + 10, D);
  Check(#$D2#$CF#$DA#$CD#$A6#$D2': '#$D7#$A6#$CB#$CE#$CF' '#$D7#$C9#$D2#$CF#$D3#$CC#$CF' '#$D3#$CC#$A6#$C4#$CF#$CD' '#$DA#$C1' '#$CD#$C9#$DB#$C5#$C0'', (Wm.Win[0].W = 110) and (Wm.Win[0].H = 60));
  Check(#$D2#$CF#$DA#$CD#$A6#$D2': '#$D0#$CF#$CC#$CF#$D6#$C5#$CE#$CE#$D1' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C9#$CC#$CF#$D3#$D8'', (Wm.Win[0].X = 20) and (Wm.Win[0].Y = 20));
  Check(#$D2#$CF#$DA#$CD#$A6#$D2': '#$D0#$CF#$DB#$CB#$CF#$C4#$D6#$C5#$CE#$C1' '#$CF#$C2#$CC#$C1#$D3#$D4#$D8' '#$CE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$D1'', Length(D) > 0);
  WmPointerMove(Wm, 0, 0, D);
  Check(#$D2#$CF#$DA#$CD#$A6#$D2': '#$CE#$C5' '#$CD#$C5#$CE#$DB#$C5' '#$CD#$A6#$CE#$A6#$CD#$D5#$CD#$D5'', (Wm.Win[0].W = MinWinW) and (Wm.Win[0].H = MinWinH));
  WmPointerMove(Wm, 5000, 5000, D);
  Check(#$D2#$CF#$DA#$CD#$A6#$D2': '#$CE#$C5' '#$D7#$C9#$C8#$CF#$C4#$C9#$D4#$D8' '#$DA#$C1' '#$C5#$CB#$D2#$C1#$CE'', (Wm.Win[0].X + Wm.Win[0].W + ShadowPx = 200) and
        (Wm.Win[0].Y + Wm.Win[0].H + ShadowPx = 120));
  WmPointerUp(Wm);
  Check(#$D2#$CF#$DA#$CD#$A6#$D2': '#$D7#$A6#$C4#$D0#$D5#$D3#$CB#$C1#$CE#$CE#$D1' '#$DA#$C1#$D7#$C5#$D2#$DB#$D5#$A4'', not Wm.Resizing);
  WmPointerMove(Wm, 10, 10, D);
  Check(#$D2#$CF#$DA#$CD#$A6#$D2': '#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4#$D0#$D5#$D3#$CB#$C1#$CE#$CE#$D1' '#$D7#$A6#$CB#$CE#$CF' '#$CE#$C5' '#$CD#$A6#$CE#$D1#$A4#$D4#$D8#$D3#$D1'', Wm.Win[0].W + Wm.Win[0].X + ShadowPx = 200);
  { заголовок, як ╕ ран╕ше, тягне в╕кно }
  WmPointerDown(Wm, Wm.Win[0].X + 10, Wm.Win[0].Y + 4, D);
  Check(#$D2#$CF#$DA#$CD#$A6#$D2': '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$D4#$D1#$C7#$CE#$C5' '#$D7#$A6#$CB#$CE#$CF', '#$C1' '#$CE#$C5' '#$CD#$A6#$CE#$D1#$A4' '#$D2#$CF#$DA#$CD#$A6#$D2'', Wm.Dragging and not Wm.Resizing);
  WmPointerUp(Wm);
  { д╕алог не ма╓ кута }
  WmInit(Wm, 300, 200);
  DlgInit(Dlg);
  WmAddDialog(Wm, 20, 20, 100, 60, @Dlg, #$E4'', 0);
  WmPointerDown(Wm, 20 + 100 + 2 - 3, 20 + 10 + 60 + 1 - 3, D);
  Check(#$D2#$CF#$DA#$CD#$A6#$D2': '#$C4#$A6#$C1#$CC#$CF#$C7' '#$CB#$D5#$D4#$C1' '#$CE#$C5' '#$CD#$C1#$A4'', not Wm.Resizing);
end;

{ "Мавпа": тисяч╕ випадкових под╕й. П╕сля кожно╖: в╕кна в межах екрана, розм╕ри не менш╕
  м╕н╕муму, а часткове перемалювання за пошкодженою областю да╓ той самий кадр, що й повне. }
procedure MonkeySelfTest;
const
  Keys: array[0..15] of LongInt =
    (kTab, kEnter, kEsc, kSpace, kLeft, kRight, kUp, kDown, kF1 + 9, Ord('a'), Ord('w'),
     Ord('m'), Ord('q'), kSuper, kBackspace, Ord('1'));
  Mods: array[0..4] of LongInt = (0, 0, modCtrl, modShift, modAlt);
var
  Wm: TWm;
  F, G: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  Seed: LongWord;
  I, J, Kind, Bad, Mismatch: LongInt;
  E: TEvent;

  function Rnd(N: LongInt): LongInt;
  begin
    Seed := Seed * 1664525 + 1013904223;
    Result := LongInt((Seed shr 8) mod LongWord(N));
  end;

begin
  BuildShowcase(Wm, F);
  FrameInitScaled(G, ShowcaseWidth, ShowcaseHeight, 1);
  RegInit(Reg);
  RegisterStandard(Reg);
  Seed := 12345;
  Bad := 0;
  Mismatch := 0;
  for I := 1 to MonkeySteps do
  begin
    Kind := Rnd(10);
    case Kind of
      0..3: E := MakeMouse(evMouseMove, Rnd(ShowcaseWidth + 20) - 10, Rnd(ShowcaseHeight + 20) - 10);
      4..5: E := MakeMouse(evMouseDown, Rnd(ShowcaseWidth), Rnd(ShowcaseHeight));
      6..7: E := MakeMouse(evMouseUp, Rnd(ShowcaseWidth), Rnd(ShowcaseHeight));
    else
      E := MakeKey(Keys[Rnd(16)], Mods[Rnd(5)]);
    end;
    { ctrl+q лише вимика╓ цикл; у тест╕ пропуска╓мо, щоб гра йшла дал╕ }
    SetLength(Dmg, 0);
    CoreHandle(Wm, Reg, E, Dmg);
    Wm.QuitRequested := False;
    WmMenuSync(Wm, Dmg);
    if Length(Dmg) > 0 then
      WmPaint(Wm, F, Dmg);
    for J := 0 to Wm.Count - 1 do
      with Wm.Win[J] do
        if (not Maxed) and (Kind <> 6) and (Kind <> 7) and
           ((W < MinWinW) or (H < MinWinH) or
            ((Wm.ViewX = 0) and (Wm.ViewY = 0) and
             ((X < 0) or (Y < MenuBarH) or
              (X + W + ShadowPx > ShowcaseWidth) or (Y + H + ShadowPx > ShowcaseHeight)))) then
          Inc(Bad);
    if (I mod 100) = 0 then
    begin
      WmPaintAll(Wm, G);
      if not SameFrames(F, G) then
      begin
        Inc(Mismatch);
        WmPaintAll(Wm, F);   { перезбира╓мо кадр, щоб не л╕чити одну помилку тисячу раз╕в }
      end;
    end;
  end;
  Check(#$CD#$C1#$D7#$D0#$C1': '#$D7#$A6#$CB#$CE#$C1' '#$DA#$C1#$D7#$D6#$C4#$C9' '#$D7' '#$CD#$C5#$D6#$C1#$C8' '#$C5#$CB#$D2#$C1#$CE#$C1' '#$CA' '#$CE#$C5' '#$CD#$C5#$CE#$DB#$A6' '#$DA#$C1' '#$CD#$A6#$CE#$A6#$CD#$D5#$CD'', Bad = 0);
  Check(#$CD#$C1#$D7#$D0#$C1': '#$DE#$C1#$D3#$D4#$CB#$CF#$D7#$C5' '#$D0#$C5#$D2#$C5#$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D0#$CF#$D7#$CE#$C9#$CD'', Mismatch = 0);
end;

{ Меню мишею: потяг-╕-в╕дпусти, в╕дпускання на заголовку й поза меню, галочки. }
procedure PressMenuSelfTest;
var
  Wm: TWm;
  F: TFrame;
  D: TRegion;
  R: TRect;
  TX, A: LongInt;
begin
  BuildShowcase(Wm, F);
  SetLength(D, 0);
  TX := MenuTitleX(Wm, 0) + 2;
  Check(#$CD#$C5#$CE#$C0': '#$CE#$C1#$D4#$C9#$D3#$CB#$C1#$CE#$CE#$D1' '#$CE#$C1' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CB#$D5' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$D3#$D0#$C9#$D3#$CF#$CB'', WmMenuPointerDown(Wm, TX, 3, D, A) and Wm.MenuOpen);
  Check(#$CD#$C5#$CE#$C0': '#$CE#$C1#$D4#$C9#$D3#$CB#$C1#$CE#$CE#$D1' '#$D0#$CF#$DA#$CE#$C1#$DE#$C5#$CE#$CF' '#$C4#$CC#$D1' '#$D7#$A6#$C4#$D0#$D5#$D3#$CB#$C1#$CE#$CE#$D1'', Wm.MenuPress);
  Check(#$CD#$C5#$CE#$C0': '#$D7#$A6#$C4#$D0#$D5#$D3#$CB#$C1#$CE#$CE#$D1' '#$CE#$C1' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CB#$D5' '#$CC#$C9#$DB#$C1#$A4' '#$D3#$D0#$C9#$D3#$CF#$CB' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$C9#$CD'',
        WmMenuPointerUp(Wm, TX, 3, D, A) and Wm.MenuOpen and (A = -1));
  Check(#$CD#$C5#$CE#$C0': '#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4#$D0#$D5#$D3#$CB#$C1#$CE#$CE#$D1' '#$D0#$CF#$DA#$CE#$C1#$DE#$CB#$C1' '#$DA#$CE#$D1#$D4#$C1'', not Wm.MenuPress);
  WmMenuClose(Wm, D);
  WmMenuPointerDown(Wm, TX, 3, D, A);
  R := DropRect(Wm);
  Check(#$CD#$C5#$CE#$C0': '#$D7#$A6#$C4#$D0#$D5#$D3#$CB#$C1#$CE#$CE#$D1' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$CE#$C0' '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4'',
        WmMenuPointerUp(Wm, R.R + 40, R.B + 40, D, A) and (not Wm.MenuOpen) and (A = -1));
  WmMenuPointerDown(Wm, TX, 3, D, A);
  R := DropRect(Wm);
  Check(#$CD#$C5#$CE#$C0': '#$D7#$A6#$C4#$D0#$D5#$D3#$CB#$C1#$CE#$CE#$D1' '#$CE#$C1' '#$D0#$D5#$CE#$CB#$D4#$A6' '#$D7#$C9#$CB#$CF#$CE#$D5#$A4' '#$CA#$CF#$C7#$CF' '#$CA' '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4'',
        WmMenuPointerUp(Wm, R.L + 8, MenuBarH + 5, D, A) and (A >= 0) and (not Wm.MenuOpen));
  Check(#$CD#$C5#$CE#$C0': '#$C2#$C5#$DA' '#$CE#$C1#$D4#$C9#$D3#$CB#$C1#$CE#$CE#$D1' '#$CE#$C1' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$D7#$A6#$C4#$D0#$D5#$D3#$CB#$C1#$CE#$CE#$D1' '#$CD#$C5#$CE#$C0' '#$CE#$C5' '#$DE#$A6#$D0#$C1#$A4'',
        not WmMenuPointerUp(Wm, 10, 10, D, A));
  WmAppAddItem(Wm, 0, 0, #$F0#$CF#$DA#$CE#$C1#$DE#$CB#$C1'', '', MiDisabled);
  WmAppCheckItem(Wm, 0, 0, Wm.Apps[0].MenuCount[0] - 1, True);
  Check(#$CD#$C5#$CE#$C0': '#$C7#$C1#$CC#$CF#$DE#$CB#$C1' '#$DA#$C1#$D0#$C9#$D3#$D5#$A4#$D4#$D8#$D3#$D1' '#$D7' '#$CD#$C5#$CE#$C0' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9'', Wm.Apps[0].MenuItems[0, Wm.Apps[0].MenuCount[0] - 1].Checked);
  Check(#$CD#$C5#$CE#$C0': '#$D0#$D5#$CE#$CB#$D4#$C9' '#$C2#$C5#$DA' '#$C7#$C1#$CC#$CF#$DE#$CB#$C9' '#$DE#$C9#$D3#$D4#$A6'', not Wm.Apps[0].MenuItems[0, 0].Checked);
end;

{ Област╕ проти "оракула": б╕това карта 48x48. Випадков╕ прямокутники, ус╕ операц╕╖. }
procedure RegionOracleSelfTest;
const
  N = 48;
var
  Seed: LongWord;
  A, B, C: TRegion;
  MA, MB: array[0..N - 1, 0..N - 1] of Boolean;
  Round_, K, X, Y, Bad, BadDisjoint, Frag0, Frag1: LongInt;
  Bnd: TRect;

  function Rnd(M: LongInt): LongInt;
  begin
    Seed := Seed * 1664525 + 1013904223;
    Result := LongInt((Seed shr 8) mod LongWord(M));
  end;

  function RandRect: TRect;
  var
    L, T: LongInt;
  begin
    L := Rnd(N); T := Rnd(N);
    Result := MakeRect(L, T, L + 1 + Rnd(N - L), T + 1 + Rnd(N - T));
  end;

  procedure Fill(var R: TRegion; var M: array of Boolean; Cnt: LongInt);
  var
    I, XX, YY: LongInt;
    Q: TRect;
  begin
    SetLength(R, 0);
    for XX := 0 to N * N - 1 do M[XX] := False;
    for I := 1 to Cnt do
    begin
      Q := RandRect;
      RgnAddRect(R, Q);
      for YY := Q.T to Q.B - 1 do
        for XX := Q.L to Q.R - 1 do
          M[YY * N + XX] := True;
    end;
  end;

  function Disjoint(const R: TRegion): Boolean;
  var
    I, J: LongInt;
  begin
    Result := True;
    for I := 0 to High(R) do
      for J := I + 1 to High(R) do
        if not RectIsEmpty(RectIntersect(R[I], R[J])) then
          Exit(False);
  end;

  function Same(const R: TRegion; const M: array of Boolean; Op: LongInt): Boolean;
  var
    XX, YY: LongInt;
    Want: Boolean;
  begin
    Result := True;
    for YY := 0 to N - 1 do
      for XX := 0 to N - 1 do
      begin
        case Op of
          0: Want := MA[YY, XX];
          1: Want := MA[YY, XX] or MB[YY, XX];
          2: Want := MA[YY, XX] and MB[YY, XX];
          3: Want := MA[YY, XX] and not MB[YY, XX];
        else Want := M[YY * N + XX];
        end;
        if RgnContains(R, XX, YY) <> Want then
          Exit(False);
      end;
  end;

var
  FlatA, FlatB: array[0..N * N - 1] of Boolean;
begin
  Seed := 777;
  Bad := 0;
  BadDisjoint := 0;
  Frag0 := 0;
  Frag1 := 0;
  for Round_ := 1 to 150 do
  begin
    Fill(A, FlatA, 1 + Rnd(6));
    Fill(B, FlatB, 1 + Rnd(6));
    for Y := 0 to N - 1 do
      for X := 0 to N - 1 do
      begin
        MA[Y, X] := FlatA[Y * N + X];
        MB[Y, X] := FlatB[Y * N + X];
      end;
    if not Disjoint(A) then Inc(BadDisjoint);
    C := Copy(A, 0, Length(A)); RgnUnionRegion(C, B);
    if not (Same(C, FlatA, 1) and Disjoint(C)) then Inc(Bad);
    C := Copy(A, 0, Length(A)); RgnIntersectRegion(C, B);
    if not (Same(C, FlatA, 2) and Disjoint(C)) then Inc(Bad);
    C := Copy(A, 0, Length(A)); RgnSubtractRegion(C, B);
    if not (Same(C, FlatA, 3) and Disjoint(C)) then Inc(Bad);
    C := Copy(A, 0, Length(A)); RgnSubtractRegion(C, B);
    Frag0 := Frag0 + Length(C);
    RgnCoalesce(C);
    Frag1 := Frag1 + Length(C);
    if not (Same(C, FlatA, 3) and Disjoint(C)) then Inc(Bad);
    C := Copy(A, 0, Length(A));
    Bnd := RgnBounds(C);
    for K := 0 to High(C) do
      if (C[K].L < Bnd.L) or (C[K].R > Bnd.R) or (C[K].T < Bnd.T) or (C[K].B > Bnd.B) then
        Inc(Bad);
    RgnOffset(C, 3, -2);
    for K := 0 to High(C) do
      if (C[K].L <> A[K].L + 3) or (C[K].T <> A[K].T - 2) then
        Inc(Bad);
  end;
  Check(#$CF#$C2#$CC#$C1#$D3#$D4#$A6': '#$CF#$D0#$C5#$D2#$C1#$C3#$A6#$A7' '#$DA#$C2#$A6#$C7#$C1#$C0#$D4#$D8#$D3#$D1' '#$DA' '#$C2#$A6#$D4#$CF#$D7#$CF#$C0' '#$CB#$C1#$D2#$D4#$CF#$C0', '#$DB#$CD#$C1#$D4#$CB#$C9' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$D4#$C9#$CE#$C1#$C0#$D4#$D8#$D3#$D1'', (Bad = 0) and (BadDisjoint = 0));
  Check(#$CF#$C2#$CC#$C1#$D3#$D4#$A6': '#$DA#$CC#$C9#$D4#$D4#$D1' '#$CE#$C5' '#$DA#$C2#$A6#$CC#$D8#$DB#$D5#$A4' '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$DB#$CD#$C1#$D4#$CB#$A6#$D7'', Frag1 <= Frag0);
  Check(#$CF#$C2#$CC#$C1#$D3#$D4#$A6': '#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$CF#$C2#$CC#$C1#$D3#$D4#$D8' '#$CD#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$CF#$D0#$C9#$D3#$C1#$CE#$C9#$CA' '#$D0#$D2#$D1#$CD#$CF#$CB#$D5#$D4#$CE#$C9#$CB'',
        RectIsEmpty(RgnBounds(nil)));
end;

{ Вишня Командер: модель на файлов╕й систем╕ в пам'ят╕. }
procedure CommanderSelfTest;
var
  Fs: TMemFs;
  C: TCommander;
  E: TEntryArray;
  I: LongInt;
  Wm: TWm;
  D: TRegion;
begin
  Fs := TMemFs.Create;
  Fs.AddDir('/'#$E4#$CF#$CB#$D5#$CD#$C5#$CE#$D4#$C9''); Fs.AddFile('/'#$E4#$CF#$CB#$D5#$CD#$C5#$CE#$D4#$C9'/'#$CC#$C9#$D3#$D4'.txt', 120);
  Fs.AddDir('/'#$ED#$C1#$CC#$C0#$CE#$CB#$C9''); Fs.AddFile('/'#$ED#$C1#$CC#$C0#$CE#$CB#$C9'/'#$D7#$C9#$DB#$CE#$D1'.pbm', 4000);
  Fs.AddFile('/a.txt', 10); Fs.AddFile('/b.txt', 20); Fs.AddDir('/'#$E1#$D2#$C8#$A6#$D7'');
  C := TCommander.Create(Fs);
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$CB#$C1#$D4#$C1#$CC#$CF#$C7#$C9' '#$D0#$C5#$D2#$DB#$C9#$CD#$C9', '#$D0#$CF#$D4#$A6#$CD' '#$DA#$C1' '#$CE#$C1#$DA#$D7#$CF#$C0'',
        (C.Panel[0].E[0].IsDir) and (C.Panel[0].E[C.Panel[0].Count - 1].Name = 'b.txt') and
        (C.Panel[0].E[C.Panel[0].Count - 2].Name = 'a.txt'));
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$D5' '#$CB#$CF#$D2#$C5#$CE#$A6' '#$CE#$C5#$CD#$C1#$A4' ".."', C.Panel[0].E[0].Name <> '..');
  C.Move(0, 1);
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$CB#$D5#$D2#$D3#$CF#$D2' '#$D2#$D5#$C8#$C1#$A4#$D4#$D8#$D3#$D1'', C.Panel[0].Cursor = 1);
  C.Move(0, 100);
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$CB#$D5#$D2#$D3#$CF#$D2' '#$CE#$C5' '#$D7#$C9#$C8#$CF#$C4#$C9#$D4#$D8' '#$DA#$C1' '#$CB#$A6#$CE#$C5#$C3#$D8'', C.Panel[0].Cursor = C.Panel[0].Count - 1);
  C.Home(0);
  C.Enter(0);
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': Enter '#$D7#$C8#$CF#$C4#$C9#$D4#$D8' '#$D5' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7'', C.Panel[0].Path <> '/');
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$D5' '#$CB#$C1#$D4#$C1#$CC#$CF#$DA#$A6' '#$A4' ".."', C.Panel[0].E[0].Name = '..');
  C.Up(0);
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$CE#$C1#$DA#$C1#$C4' '#$D5' '#$CB#$CF#$D2#$A6#$CE#$D8' '#$A6' '#$CB#$D5#$D2#$D3#$CF#$D2' '#$CE#$C1' '#$CB#$CF#$CC#$C9#$DB#$CE#$D8#$CF#$CD#$D5' '#$CB#$C1#$D4#$C1#$CC#$CF#$DA#$A6'',
        (C.Panel[0].Path = '/') and (C.Panel[0].E[C.Panel[0].Cursor].Name = #$E1#$D2#$C8#$A6#$D7''));
  { коп╕ювання з л╕во╖ на праву }
  C.GoTo_(0, '/'); C.GoTo_(1, '/'#$E1#$D2#$C8#$A6#$D7'');
  C.Panel[0].Cursor := 0;
  for I := 0 to C.Panel[0].Count - 1 do
    if C.Panel[0].E[I].Name = 'a.txt' then C.Panel[0].Cursor := I;
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$DA#$C1#$D0#$C9#$D4' '#$CB#$CF#$D0#$A6#$C0#$D7#$C1#$CE#$CE#$D1' '#$DA#$C2#$C9#$D2#$C1#$A4' '#$CF#$C4#$C9#$CE' '#$C5#$CC#$C5#$CD#$C5#$CE#$D4'', C.RequestCopy and (C.Pend.N = 1) and (C.Pend.Conflicts = 0));
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$C4#$CF' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D3#$CB#$CF#$D0#$A6#$CA#$CF#$D7#$C1#$CE#$CF'', not Fs.Exists('/'#$E1#$D2#$C8#$A6#$D7'/a.txt'));
  C.Confirm;
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$D0#$A6#$D3#$CC#$D1' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1' '#$C6#$C1#$CA#$CC' '#$D3#$CB#$CF#$D0#$A6#$CA#$CF#$D7#$C1#$CE#$CF'', Fs.Exists('/'#$E1#$D2#$C8#$A6#$D7'/a.txt') and Fs.Exists('/a.txt'));
  { конфл╕кт: ╕снуюче не перезапису╓ться }
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$CB#$CF#$D0#$A6#$C0#$D7#$C1#$CE#$CE#$D1' '#$DA#$CE#$C1#$C8#$CF#$C4#$C9#$D4#$D8' '#$CB#$CF#$CE#$C6#$CC#$A6#$CB#$D4'', C.RequestCopy and (C.Pend.Conflicts = 1));
  C.Confirm;
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$CB#$CF#$CE#$C6#$CC#$A6#$CB#$D4' '#$D0#$D2#$CF#$D0#$D5#$DD#$C5#$CE#$CF', '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$DA#$C1#$D0#$C9#$D3#$C1#$CE#$CF'', (C.LastSkipped = 1) and (C.LastDone = 0));
  { скасування запиту }
  C.RequestCopy; C.Cancel;
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$D3#$CB#$C1#$D3#$CF#$D7#$C1#$CE#$C9#$CA' '#$DA#$C1#$D0#$C9#$D4' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$CC#$C9#$DB#$C1#$A4'', C.Pend.Kind = opNone);
  { видалення йде в Кошик }
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$DA#$C1#$D0#$C9#$D4' '#$D7#$C9#$C4#$C1#$CC#$C5#$CE#$CE#$D1'', C.RequestDelete);
  C.Confirm;
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$C6#$C1#$CA#$CC' '#$D5' '#$EB#$CF#$DB#$C9#$CB#$D5', '#$C1' '#$CE#$C5' '#$D3#$D4#$C5#$D2#$D4#$C9#$CA'', (not Fs.Exists('/a.txt')) and Fs.Exists('/'#$EB#$CF#$DB#$C9#$CB'/a.txt'));
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$D3#$CB#$C1#$D3#$D5#$D7#$C1#$CE#$CE#$D1' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$D7#$C9#$C4#$C1#$CC#$C5#$CE#$C5'', C.Undo and Fs.Exists('/a.txt') and (not Fs.Exists('/'#$EB#$CF#$DB#$C9#$CB'/a.txt')));
  { в╕дм╕тка проб╕лом ╕ перем╕щення двох }
  C.GoTo_(0, '/'); C.Active := 0;
  C.Panel[0].Cursor := 0;
  for I := 0 to C.Panel[0].Count - 1 do
    if C.Panel[0].E[I].Name = 'b.txt' then C.Panel[0].Cursor := I;
  C.KeyDown(kSpace, 0);
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$D0#$D2#$CF#$C2#$A6#$CC' '#$D0#$CF#$DA#$CE#$C1#$DE#$C1#$A4' '#$C5#$CC#$C5#$CD#$C5#$CE#$D4'', C.Panel[0].Marked[C.Panel[0].Count - 1]);
  C.Panel[0].Cursor := 0;
  for I := 0 to C.Panel[0].Count - 1 do
    if C.Panel[0].E[I].Name = 'a.txt' then C.Panel[0].Cursor := I;
  C.KeyDown(kSpace, 0);
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$DA#$C1#$D0#$C9#$D4' '#$D0#$C5#$D2#$C5#$CD#$A6#$DD#$C5#$CE#$CE#$D1' '#$C2#$C5#$D2#$C5' '#$D0#$CF#$DA#$CE#$C1#$DE#$C5#$CE#$A6'',
        C.RequestMove and (C.Pend.N = 2));
  C.Confirm;
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$C6#$C1#$CA#$CC#$C9' '#$D0#$C5#$D2#$C5#$CD#$A6#$DD#$C5#$CE#$CF'', Fs.Exists('/'#$E1#$D2#$C8#$A6#$D7'/b.txt') and (not Fs.Exists('/b.txt')));
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$D3#$CB#$C1#$D3#$D5#$D7#$C1#$CE#$CE#$D1' '#$D0#$C5#$D2#$C5#$CD#$A6#$DD#$C5#$CE#$CE#$D1' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$CF#$C2#$C9#$C4#$D7#$C1'', C.Undo and Fs.Exists('/b.txt') and Fs.Exists('/a.txt'));
  { створення каталогу }
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C1' '#$CE#$C1#$DA#$D7#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$C1'', (not C.RequestMkDir('')) and (not C.RequestMkDir('a/b')));
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$DA#$C1#$D0#$C9#$D4' '#$CE#$CF#$D7#$CF#$C7#$CF' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7#$D5'', C.RequestMkDir(#$EE#$CF#$D7#$C9#$CA''));
  C.Confirm;
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$CB#$C1#$D4#$C1#$CC#$CF#$C7' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF'', Fs.IsDir('/'#$EE#$CF#$D7#$C9#$CA''));
  C.Undo;
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$D3#$CB#$C1#$D3#$D5#$D7#$C1#$CE#$CE#$D1' '#$D0#$D2#$C9#$C2#$C9#$D2#$C1#$A4' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7'', not Fs.Exists('/'#$EE#$CF#$D7#$C9#$CA''));
  { каталог не коп╕ю╓ться в самого себе }
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$D4#$C5#$CB#$C1' '#$CE#$C5' '#$CB#$CF#$D0#$A6#$C0#$A4#$D4#$D8#$D3#$D1' '#$D5' '#$D7#$CC#$C1#$D3#$CE#$D5' '#$D0#$A6#$C4#$D4#$C5#$CB#$D5'', not Fs.Copy('/'#$E4#$CF#$CB#$D5#$CD#$C5#$CE#$D4#$C9'', '/'#$E4#$CF#$CB#$D5#$CD#$C5#$CE#$D4#$C9'/'#$CB#$CF#$D0#$A6#$D1''));
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': Fs.List '#$D7#$A6#$C4#$C4#$C1#$A4' '#$D7#$CD#$A6#$D3#$D4'', Fs.List('/'#$E4#$CF#$CB#$D5#$CD#$C5#$CE#$D4#$C9'', E) and (Length(E) = 1));
  { клав╕ш╕ через в╕кно системи }
  WmInit(Wm, 480, 270);
  WmAddCommander(Wm, 20, 20, 300, 150, C, #$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2'', 0);
  SetLength(D, 0);
  C.GoTo_(0, '/');
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$CB#$CC#$C1#$D7#$A6#$DB#$C1' v '#$CA#$C4#$C5' '#$DE#$C5#$D2#$C5#$DA' '#$D7#$A6#$CB#$CE#$CF' '#$CA' '#$D0#$CF#$DB#$CB#$CF#$C4#$D6#$D5#$A4' '#$CA#$CF#$C7#$CF'',
        WmCommanderKey(Wm, kDown, 0, D) and (C.Panel[0].Cursor = 1) and (Length(D) > 0));
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': Tab '#$CD#$A6#$CE#$D1#$A4' '#$C1#$CB#$D4#$C9#$D7#$CE#$D5' '#$D0#$C1#$CE#$C5#$CC#$D8'', WmCommanderKey(Wm, kTab, 0, D) and (C.Active = 1));
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$DE#$D5#$D6#$A6' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6' '#$CE#$C5' '#$DA#$C1#$C2#$C9#$D2#$C1#$A4'', not WmCommanderKey(Wm, Ord('z'), 0, D));
  C.Free;
  Fs.Free;
end;

{ Налаштування системи (ADR 0018): формат, помилки, атомарний запис, збереження пошкодженого файла. }
procedure SettingsSelfTest;
var
  C, D, E: TPrefs;
  Dir, P, Txt: string;
  Sl: TStringList;
  OldIconStyle: LongInt;
begin
  FillChar(C, SizeOf(C), 0); FillChar(D, SizeOf(D), 0);
  ScreenCfgDefault(C.Screen); C.KeyDelay := 1; C.KeyRate := 1;
  C.Screen.Canvas := 0; C.Screen.ScaleSel := 3; C.KeyDelay := 3; C.KeyRate := 2;
  D.Screen.Canvas := 1; D.Screen.ScaleSel := 0;
  Check(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1': '#$DD#$CF' '#$DA#$C1#$D0#$C9#$D3#$C1#$CC#$C9', '#$D4#$C5' '#$CA' '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$CC#$C9'',
        (SettingsParse(SettingsSerialize(C), D) = '') and (D.Screen.Canvas = 0) and (D.Screen.ScaleSel = 3) and (D.KeyDelay = 3) and (D.KeyRate = 2));
  D.Screen.Canvas := 1; D.Screen.ScaleSel := 2;
  Check(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1': '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$A6' '#$CB#$CC#$C0#$DE#$A6' '#$CA' '#$CB#$CF#$CD#$C5#$CE#$D4#$C1#$D2#$A6' '#$A6#$C7#$CE#$CF#$D2#$D5#$C0#$D4#$D8#$D3#$D1', '#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6' '#$CB#$CC#$C0#$DE#$A6' '#$CC#$C9#$DB#$C1#$C0#$D4#$D8' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1'',
        (SettingsParse('# '#$CB#$CF#$CD#$C5#$CE#$D4#$C1#$D2'' + LineEnding + 'future.key=abc' + LineEnding + 'screen.canvas=2' + LineEnding, D) = '') and
        (D.Screen.Canvas = 2) and (D.Screen.ScaleSel = 2));
  D.Screen.Canvas := 1; D.Screen.ScaleSel := 2;
  Check(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1': '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1', Cfg '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4#$D4#$D8#$D3#$D1'',
        (SettingsParse('screen.canvas=1' + LineEnding + 'screen.scale=9', D) <> '') and (D.Screen.Canvas = 1) and (D.Screen.ScaleSel = 2));
  Check(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1': '#$D2#$D1#$C4#$CF#$CB' '#$C2#$C5#$DA' "=" '#$A6' '#$D3#$CD#$A6#$D4#$D1' '#$DA#$C1#$CD#$A6#$D3#$D4#$D8' '#$DE#$C9#$D3#$CC#$C1' '#$C3#$C5' '#$D0#$CF#$CD#$C9#$CC#$CB#$C1'',
        (SettingsParse(#$C2#$C5#$DA#$D3#$C5#$CE#$D3#$D5'', D) <> '') and (SettingsParse('screen.canvas=abc', D) <> '') and
        (SettingsParse('version=99', D) <> ''));
  Check(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1': '#$CB#$CC#$C0#$DE#$A6' '#$CB#$CC#$C1#$D7#$A6#$C1#$D4#$D5#$D2#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$C0#$D4#$D8#$D3#$D1' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9'',
        (SettingsParse('keyboard.delay=9', D) <> '') and (SettingsParse('keyboard.rate=-1', D) <> ''));
  OldIconStyle := IconStyle;
  RepApply(2, 0);
  IconStyleApply(1);
  PrefsCollect(E);
  RepApply(1, 1);
  IconStyleApply(0);
  PrefsApply(E);
  Check(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1': '#$DA#$C2#$A6#$D2' '#$A6' '#$DA#$C1#$D3#$D4#$CF#$D3#$D5#$D7#$C1#$CE#$CE#$D1' '#$DA#$CE#$C1#$DE#$C5#$CE#$D8' '#$D3#$C9#$D3#$D4#$C5#$CD#$C9'', (RepDelaySel = 2) and (RepRateSel = 0));
  Check(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1': '#$DA#$C2#$A6#$D2' '#$A6' '#$DA#$C1#$D3#$D4#$CF#$D3#$D5#$D7#$C1#$CE#$CE#$D1' '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4' '#$D3#$D4#$C9#$CC#$D8' '#$DA#$CE#$C1#$DE#$CB#$A6#$D7'', IconStyle = 1);
  IconStyleApply(OldIconStyle);
  Check(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1': '#$C6#$CF#$D2#$CD#$C1#$D4' '#$C7#$CF#$C4#$C9#$CE#$CE#$C9#$CB#$C1' '#$DA#$C1#$D0#$C9#$D3#$D5#$A4#$D4#$D8#$D3#$D1' '#$CA' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9'',
        (SettingsParse('clock.format=9', E) <> '') and (SettingsParse('clock.format=1', E) = '') and (E.ClockFmt = 1));
  RepApply(1, 1);
  Dir := IncludeTrailingPathDelimiter(GetTempDir) + 'vy_settings_test_' + IntToStr(GetProcessID);
  P := Dir + PathDelim + 'sub' + PathDelim + 'settings.conf';
  D.Screen.Canvas := 1; D.Screen.ScaleSel := 0;
  Check(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1': '#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$CA' '#$C6#$C1#$CA#$CC' '#$CE#$C5' '#$D0#$CF#$CD#$C9#$CC#$CB#$C1' '#$A6' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$CD#$A6#$CE#$D1#$A4'', (SettingsLoad(P, D) = '') and (D.Screen.Canvas = 1));
  Check(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1': '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$DB#$CC#$D1#$C8' '#$D7#$C9#$CD#$C9#$CB#$C1#$A4' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CE#$D1'', (SettingsSave('', C) = '') and (SettingsLoad('', D) = ''));
  Check(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1': '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CE#$D1' '#$D3#$D4#$D7#$CF#$D2#$C0#$A4' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7#$C9' '#$CA' '#$C6#$C1#$CA#$CC'', (SettingsSave(P, C) = '') and FileExists(P) and
        not FileExists(P + '.tmp'));
  D.Screen.Canvas := 1; D.Screen.ScaleSel := 0;
  Check(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1': '#$C6#$C1#$CA#$CC' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1' '#$CE#$C1#$DA#$C1#$C4'', (SettingsLoad(P, D) = '') and (D.Screen.Canvas = 0) and (D.Screen.ScaleSel = 3));
  C.Screen.Canvas := 2; C.Screen.ScaleSel := 1;
  Check(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1': '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C9#$CA' '#$DA#$C1#$D0#$C9#$D3' '#$DA#$C1#$CD#$A6#$CE#$C0#$A4' '#$C6#$C1#$CA#$CC'', (SettingsSave(P, C) = '') and (SettingsLoad(P, D) = '') and
        (D.Screen.Canvas = 2) and (D.Screen.ScaleSel = 1));
  Sl := TStringList.Create;
  try
    Sl.Text := 'screen.canvas=7';
    Sl.SaveToFile(P);
  finally
    Sl.Free;
  end;
  Check(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1': '#$D0#$CF#$DB#$CB#$CF#$C4#$D6#$C5#$CE#$C9#$CA' '#$C6#$C1#$CA#$CC' '#$D0#$CF#$D7#$A6#$C4#$CF#$CD#$CC#$D1#$A4' '#$D0#$CF#$CD#$C9#$CC#$CB#$D5'', SettingsLoad(P, D) <> '');
  Check(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1': '#$D0#$CF#$DB#$CB#$CF#$C4#$D6#$C5#$CE#$C9#$CA' '#$C6#$C1#$CA#$CC' '#$D0#$C5#$D2#$C5#$C4' '#$DA#$C1#$CD#$A6#$CE#$CF#$C0' '#$CB#$CF#$D0#$A6#$C0#$A4#$D4#$D8#$D3#$D1' '#$D7' .bad',
        (SettingsSave(P, C) = '') and FileExists(P + '.bad') and (SettingsLoad(P, D) = ''));
  DeleteFile(P); DeleteFile(P + '.bad');
  RemoveDir(Dir + PathDelim + 'sub'); RemoveDir(Dir);
end;

{ Миша: подв╕йне клацання (час переда╓ тест), под╕я в журнал╕, розгортання по назв╕, список д╕алогу,
  стор╕нка "Миша", меж╕ вибору. }
procedure MouseSelfTest;
var
  T: TClickTracker;
  E: TEvent;
  Wm: TWm;
  F: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  Top, X, Y: LongInt;
  P, Q: TPrefs;

  procedure Send(Kind, PX, PY: LongInt);
  begin
    SetLength(Dmg, 0);
    CoreHandle(Wm, Reg, MakeMouse(Kind, PX, PY), Dmg);
    if Length(Dmg) > 0 then
      WmPaint(Wm, F, Dmg);
  end;

  procedure PressKey(K: LongInt);
  begin
    SetLength(Dmg, 0);
    CoreHandle(Wm, Reg, MakeKey(K, 0), Dmg);
    if Length(Dmg) > 0 then
      WmPaint(Wm, F, Dmg);
  end;

begin
  MouseApply(1, 1);
  FillChar(T, SizeOf(T), 0);
  Check(#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C5' '#$CB#$CC#$C1#$C3#$C1#$CE#$CE#$D1': '#$D0#$C5#$D2#$DB#$C5' '#$CE#$C5' '#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C5', '#$C4#$D2#$D5#$C7#$C5' '#$D7' '#$CD#$C5#$D6#$C1#$C8' 0,5 '#$D3' '#$A6' 4 '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7' '#$D4#$C1#$CB'',
        (not ClickIsDouble(T, 10, 10, 1000)) and ClickIsDouble(T, 11, 10, 1300));
  Check(#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C5' '#$CB#$CC#$C1#$C3#$C1#$CE#$CE#$D1': '#$D0#$A6#$D3#$CC#$D1' '#$D0#$C1#$D2#$C9' '#$CE#$C1#$D3#$D4#$D5#$D0#$CE#$C5' '#$D0#$CF#$DE#$C9#$CE#$C1#$A4' '#$CE#$CF#$D7#$D5', '#$C1' '#$CE#$C5' '#$D4#$D2#$C5#$D4#$A4' '#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C5'',
        (not ClickIsDouble(T, 11, 10, 1400)) and ClickIsDouble(T, 11, 10, 1500));
  FillChar(T, SizeOf(T), 0);
  ClickIsDouble(T, 10, 10, 1000);
  Check(#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C5' '#$CB#$CC#$C1#$C3#$C1#$CE#$CE#$D1': '#$C4#$C1#$CC#$C5#$CB#$CF' ('#$C2#$A6#$CC#$D8#$DB#$C5' '#$C4#$CF#$D0#$D5#$D3#$CB#$D5') '#$C1#$C2#$CF' '#$D0#$A6#$DA#$CE#$CF' ('#$D0#$CF#$CE#$C1#$C4' 0,5 '#$D3') '#$CE#$C5' '#$D2#$C1#$C8#$D5#$A4#$D4#$D8#$D3#$D1'',
        (not ClickIsDouble(T, 30, 30, 1100)) and (not ClickIsDouble(T, 30, 30, 1700)));
  MouseApply(0, 1);
  FillChar(T, SizeOf(T), 0);
  ClickIsDouble(T, 10, 10, 1000);
  Check(#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C5' '#$CB#$CC#$C1#$C3#$C1#$CE#$CE#$D1': "'#$DB#$D7#$C9#$C4#$CB#$C5'" (0,3 '#$D3') '#$CE#$C5' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' 0,4 '#$D3'', not ClickIsDouble(T, 10, 10, 1400));
  Check(#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C5' '#$CB#$CC#$C1#$C3#$C1#$CE#$CE#$D1': '#$CE#$CF#$CD#$C5#$D2' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1' '#$CA' '#$CE#$C5' '#$CD#$A6#$CE#$D1#$A4' '#$D7#$C9#$C2#$A6#$D2'',
        (not MouseApply(9, 0)) and (not MouseApply(0, 9)) and (DblMs = 300));
  MouseApply(1, 1);
  Check(#$D6#$D5#$D2#$CE#$C1#$CC': '#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C5' '#$CB#$CC#$C1#$C3#$C1#$CE#$CE#$D1' '#$D0#$C9#$DB#$C5#$D4#$D8#$D3#$D1' '#$CA' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1'',
        (EventToLine(MakeMouse(evMouseDouble, 0, 0)) = 'dd') and
        (LineToEvent('dd', 5, 6, E) = '') and (E.Kind = evMouseDouble) and (E.X = 5) and (E.Y = 6));
  BuildShowcase(Wm, F);
  RegInit(Reg);
  RegisterStandard(Reg);
  Top := Wm.Count - 1;
  X := Wm.Win[Top].X + 20;
  Y := Wm.Win[Top].Y + 2;
  Check(#$D7#$A6#$CB#$CE#$CF' '#$DD#$C5' '#$CE#$C5' '#$D2#$CF#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$CF'', not Wm.Win[Top].Maxed);
  Send(evMouseDouble, X, Y);
  Send(evMouseUp, X, Y);
  Check(#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C5' '#$CB#$CC#$C1#$C3#$C1#$CE#$CE#$D1' '#$D0#$CF' '#$CE#$C1#$DA#$D7#$A6' '#$D2#$CF#$DA#$C7#$CF#$D2#$D4#$C1#$A4' '#$D7#$A6#$CB#$CE#$CF'', Wm.Win[Top].Maxed);
  Send(evMouseDouble, Wm.Win[Top].X + 20, Wm.Win[Top].Y + 2);
  Send(evMouseUp, Wm.Win[Top].X + 20, Wm.Win[Top].Y + 2);
  Check(#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C5' '#$CB#$CC#$C1#$C3#$C1#$CE#$CE#$D1' '#$D0#$CF' '#$CE#$C1#$DA#$D7#$A6' '#$D2#$CF#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$CF#$C7#$CF' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$D2#$CF#$DA#$CD#$A6#$D2'', not Wm.Win[Top].Maxed);
  SetLength(Dmg, 0);
  WmSettingsOpen(Wm, Dmg);
  Top := Wm.Count - 1;
  Send(evMouseDown, Wm.Win[Top].X + 1 + 20, Wm.Win[Top].Y + TitleH + 18 + 25);
  Send(evMouseUp, Wm.Win[Top].X + 1 + 20, Wm.Win[Top].Y + TitleH + 18 + 25);
  Check(#$CB#$CC#$C1#$C3#$C1#$CE#$CE#$D1' '#$D0#$CF' '#$D4#$D2#$C5#$D4#$D8#$CF#$CD#$D5' '#$D0#$D5#$CE#$CB#$D4#$D5' '#$D3#$D0#$C9#$D3#$CB#$D5' '#$D7#$C9#$C2#$C9#$D2#$C1#$A4' "'#$ED#$C9#$DB#$C1'"', Wm.SetDlg.Ctl[1].Sel = 2);
  Send(evMouseDouble, Wm.Win[Top].X + 1 + 20, Wm.Win[Top].Y + TitleH + 18 + 25);
  Check(#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C5' '#$CB#$CC#$C1#$C3#$C1#$CE#$CE#$D1' '#$D0#$CF' '#$D0#$D5#$CE#$CB#$D4#$D5' '#$D3#$D0#$C9#$D3#$CB#$D5' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$D5' "'#$ED#$C9#$DB#$C1'"',
        (Wm.SetId = 0) and (Wm.MouseId <> 0) and (Wm.Win[Wm.Count - 1].Title = #$ED#$C9#$DB#$C1'') and
        (Wm.MouseDlg.Ctl[1].Sel = DblSel) and (Wm.MouseDlg.Ctl[3].Sel = PtrSel));
  Wm.MouseDlg.Ctl[1].Sel := 3;
  Wm.MouseDlg.Ctl[3].Sel := 2;
  PressKey(kEnter);
  Check(#$CD#$C9#$DB#$C1': "'#$FA#$C1#$D3#$D4#$CF#$D3#$D5#$D7#$C1#$D4#$C9'" '#$D7#$A6#$C4#$C4#$C1#$A4' '#$D7#$C9#$C2#$A6#$D2', '#$D7#$A6#$CB#$CE#$CF' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1'',
        Wm.MouseApply and (Wm.MouseDblSel = 3) and (Wm.MousePtrSel = 2) and (Wm.MouseId <> 0));
  Check(#$CD#$C9#$DB#$C1': '#$D7#$C9#$C2#$A6#$D2' '#$C4#$A6#$A4': '#$A6#$CE#$D4#$C5#$D2#$D7#$C1#$CC' 0,9 '#$D3' '#$A6' '#$DB#$D7#$C9#$C4#$CB#$A6#$D3#$D4#$D8' 3/2',
        MouseApply(3, 2) and (DblMs = 900) and (PtrNumTab[PtrSel] = 3) and (PtrDenTab[PtrSel] = 2));
  PrefsCollect(P);
  MouseApply(1, 1);
  Q := P;
  Check(#$CD#$C9#$DB#$C1': '#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1' '#$DA#$C1#$D0#$C9#$D3#$D5#$C0#$D4#$D8#$D3#$D1' '#$CA' '#$DE#$C9#$D4#$C1#$C0#$D4#$D8#$D3#$D1' '#$D2#$C1#$DA#$CF#$CD' '#$DA' '#$D2#$C5#$DB#$D4#$CF#$C0'',
        (SettingsParse(SettingsSerialize(P), Q) = '') and (Q.MouseDouble = 3) and (Q.MouseSpeed = 2));
  Check(#$CD#$C9#$DB#$C1': '#$CB#$CC#$C0#$DE#$A6' '#$C6#$C1#$CA#$CC#$C1' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$C0#$D4#$D8#$D3#$D1'',
        (SettingsParse('mouse.double=9', Q) <> '') and (SettingsParse('mouse.speed=-1', Q) <> ''));
  PressKey(kEsc);
  Check(#$CD#$C9#$DB#$C1': Esc '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$D5'', Wm.MouseId = 0);
end;

{ Мережа: розб╕р fib_trie, назви стан╕в, рядок ╕нтерфейсу, стор╕нка. }
procedure NetSelfTest;
const
  Fib = 'Main:' + LineEnding +
        '  +-- 0.0.0.0/0 3 0 5' + LineEnding +
        '     +-- 10.0.2.0/24 2 0 2' + LineEnding +
        '        |-- 10.0.2.0' + LineEnding +
        '           /32 link BROADCAST' + LineEnding +
        '        |-- 10.0.2.15' + LineEnding +
        '           /32 host LOCAL' + LineEnding +
        '        |-- 10.0.2.255' + LineEnding +
        '           /32 link BROADCAST' + LineEnding +
        '     +-- 127.0.0.0/8 2 0 2' + LineEnding +
        '        |-- 127.0.0.1' + LineEnding +
        '           /32 host LOCAL' + LineEnding +
        'Local:' + LineEnding +
        '        |-- 10.0.2.15' + LineEnding +
        '           /32 host LOCAL' + LineEnding;
var
  A: array[0..NetMax - 1] of string;
  N: LongInt;
  I: TNetIface;
  Info: TNetInfo;
  Wm: TWm;
  Dmg: TRegion;
begin
  N := NetParseFibTrie(Fib, A);
  Check(#$CD#$C5#$D2#$C5#$D6#$C1': '#$DA' fib_trie '#$C2#$C5#$D2#$C5#$D4#$D8#$D3#$D1' '#$CF#$C4#$CE#$C1' '#$CC#$CF#$CB#$C1#$CC#$D8#$CE#$C1' '#$C1#$C4#$D2#$C5#$D3#$C1' '#$C2#$C5#$DA' 127.* '#$A6' '#$C2#$C5#$DA' '#$D0#$CF#$D7#$D4#$CF#$D2#$A6#$D7'',
        (N = 1) and (A[0] = '10.0.2.15'));
  Check(#$CD#$C5#$D2#$C5#$D6#$C1': '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D4#$C5#$CB#$D3#$D4' '#$CE#$C5' '#$C4#$C1#$A4' '#$C1#$C4#$D2#$C5#$D3'', NetParseFibTrie('', A) = 0);
  Check(#$CD#$C5#$D2#$C5#$D6#$C1': '#$CE#$C1#$DA#$D7#$C9' '#$D3#$D4#$C1#$CE#$A6#$D7'',
        SameRawBytes(NetStateName('up'), #$D0#$BF#$D1#$80#$D0#$B0#$D1#$86#$D1#$8E#$D1#$94) and
        SameRawBytes(NetStateName('down'), #$D0#$B2#$D0#$B8#$D0#$BC#$D0#$BA#$D0#$BD#$D0#$B5#$D0#$BD#$D0#$BE) and
        SameRawBytes(NetStateName('dormant'), #$D0#$BD#$D0#$B5#$D0#$B2#$D1#$96#$D0#$B4#$D0#$BE#$D0#$BC#$D0#$BE));
  I.Name := 'eth0'; I.State := 'up'; I.Mac := '52:54:00:12:34:56';
  Check(#$CD#$C5#$D2#$C5#$D6#$C1': '#$D2#$D1#$C4#$CF#$CB' '#$A6#$CE#$D4#$C5#$D2#$C6#$C5#$CA#$D3#$D5'', SameRawBytes(NetIfaceLine(I), 'eth0  ' + #$D0#$BF#$D1#$80#$D0#$B0#$D1#$86#$D1#$8E#$D1#$94 + '  52:54:00:12:34:56'));
  NetRead(Info, #$CB#$C1#$D4#$C1#$CC#$CF#$C7#$D5'-'#$CE#$C5#$CD#$C1'-' + IntToStr(GetProcessID), #$C6#$C1#$CA#$CC#$D5'-'#$CE#$C5#$CD#$C1'');
  Check(#$CD#$C5#$D2#$C5#$D6#$C1': '#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7#$C9' '#$CE#$C5' '#$D0#$CF#$CD#$C9#$CC#$CB#$C1', '#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA'', (Info.Count = 0) and (Info.AddrCount = 0));
  WmInit(Wm, 960, 540);
  SetLength(Dmg, 0);
  WmNetworkOpen(Wm, Dmg);
  Check(#$CD#$C5#$D2#$C5#$D6#$C1': '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1' '#$CA' '#$CE#$C5' '#$C4#$D5#$C2#$CC#$C0#$A4#$D4#$D8#$D3#$D1'', (Wm.NetId <> 0) and (Wm.Count = 1));
  WmNetworkOpen(Wm, Dmg);
  Check(#$CD#$C5#$D2#$C5#$D6#$C1': '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1' '#$D0#$A6#$C4#$CE#$A6#$CD#$C1#$A4' '#$D4#$C5' '#$D3#$C1#$CD#$C5' '#$D7#$A6#$CB#$CE#$CF'', Wm.Count = 1);
end;

{ Годинник: формат, дата, стор╕нка "Дата й час", малювання в стр╕чц╕. }
procedure ClockSelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Dmg: TRegion;
  A, B: LongInt;
  X, Y: LongInt;
  Diff: Boolean;
begin
  Check(#$C7#$CF#$C4#$C9#$CE#$CE#$C9#$CB': 24 '#$C7#$CF#$C4#$C9#$CE#$C9'', (ClockFormat(14, 5, clk24) = '14:05') and (ClockFormat(0, 0, clk24) = '00:00'));
  Check(#$C7#$CF#$C4#$C9#$CE#$CE#$C9#$CB': 12 '#$C7#$CF#$C4#$C9#$CE', '#$D0#$A6#$D7#$CE#$A6#$DE' '#$A6' '#$D0#$A6#$D7#$C4#$C5#$CE#$D8'',
        (ClockFormat(0, 7, clk12) = '12:07 AM') and (ClockFormat(12, 0, clk12) = '12:00 PM') and
        (ClockFormat(15, 30, clk12) = '3:30 PM'));
  Check(#$C7#$CF#$C4#$C9#$CE#$CE#$C9#$CB': "'#$CE#$C5' '#$D0#$CF#$CB#$C1#$DA#$D5#$D7#$C1#$D4#$C9'" '#$C4#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB'', ClockFormat(10, 10, clkOff) = '');
  Check(#$C7#$CF#$C4#$C9#$CE#$CE#$C9#$CB': '#$C4#$C1#$D4#$C1'', ClockDateText(2026, 3, 9) = '2026-03-09');
  Check(#$C7#$CF#$C4#$C9#$CE#$CE#$C9#$CB': '#$CE#$C1#$DA#$D7#$C1' '#$D0#$CF#$D1#$D3#$D5'', (ClockZoneText(0) = 'UTC') and (ClockZoneText(120) = 'UTC+2') and
        (ClockZoneText(-210) = 'UTC-3:30'));
  Check(#$C7#$CF#$C4#$C9#$CE#$CE#$C9#$CB': '#$CE#$CF#$CD#$C5#$D2' '#$C6#$CF#$D2#$CD#$C1#$D4#$D5' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', (not ClockApply(7)) and ClockApply(1) and (ClockFmt = 1));
  ClockApply(0);
  WmInit(Wm, 480, 270);
  FrameInit(F, 480, 270);
  FrameInit(G, 480, 270);
  WmPaintAll(Wm, F);
  Wm.ClockText := '14:05';
  WmPaintAll(Wm, G);
  Diff := False;
  for Y := 0 to 9 do
    for X := 300 to 479 do
      if FrameGet(F, X, Y) <> FrameGet(G, X, Y) then
        Diff := True;
  Check(#$C7#$CF#$C4#$C9#$CE#$CE#$C9#$CB': '#$DE#$C1#$D3' '#$D5' '#$D3#$D4#$D2#$A6#$DE#$C3#$A6' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$A7#$A7' '#$D0#$D2#$C1#$D7#$D5' '#$DE#$C1#$D3#$D4#$C9#$CE#$D5'', Diff);
  SetLength(Dmg, 0);
  WmClockOpen(Wm, Dmg);
  Check(#$C7#$CF#$C4#$C9#$CE#$CE#$C9#$CB': '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1', '#$D5' '#$D3#$D0#$C9#$D3#$CB#$D5' '#$D0#$CF#$D4#$CF#$DE#$CE#$C9#$CA' '#$C6#$CF#$D2#$CD#$C1#$D4'',
        (Wm.ClockId <> 0) and (Wm.ClockDlg.Ctl[2].Sel = ClockFmt));
  Wm.ClockDlg.Ctl[2].Sel := 2;
  Wm.ClockDlg.Result := 1;
  WmClockTake(Wm, Dmg);
  Check(#$C7#$CF#$C4#$C9#$CE#$CE#$C9#$CB': "'#$FA#$C1#$D3#$D4#$CF#$D3#$D5#$D7#$C1#$D4#$C9'" '#$D7#$A6#$C4#$C4#$C1#$A4' '#$D7#$C9#$C2#$A6#$D2', '#$D7#$A6#$CB#$CE#$CF' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1'', Wm.ClockApply and (Wm.ClockSel = 2) and (Wm.ClockId <> 0));
  Wm.ClockApply := False;
  { "Доступ агент╕в": р╕вень признача╓ лише людина, проф╕ль м╕ня╓ться й просить зберегти }
  AccessFull(AgentProfile);
  SetLength(Dmg, 0);
  WmAccessOpen(Wm, Dmg);
  Check(#$C4#$CF#$D3#$D4#$D5#$D0': '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1'', Wm.AccessId <> 0);
  Wm.AccessDlg.Ctl[1].Sel := Ord(arFiles);
  Wm.AccessDlg.Ctl[2].Sel := Ord(alNone);
  Wm.AccessDlg.Result := 1;
  WmAccessTake(Wm, Dmg);
  Check(#$C4#$CF#$D3#$D4#$D5#$D0': "'#$F0#$D2#$C9#$DA#$CE#$C1#$DE#$C9#$D4#$C9'" '#$DA#$CE#$A6#$CD#$C1#$A4' '#$D0#$D2#$C1#$D7#$CF' '#$CA' '#$D0#$D2#$CF#$D3#$C9#$D4#$D8' '#$DA#$C2#$C5#$D2#$C5#$C7#$D4#$C9'',
        (AgentProfile.Level[arFiles] = alNone) and (AgentProfile.Level[arScreen] = alFull) and Wm.AccessApply);
  Check(#$C4#$CF#$D3#$D4#$D5#$D0': '#$D7#$A6#$CB#$CE#$CF' '#$D0#$C5#$D2#$C5#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$CF' '#$DA' '#$CE#$CF#$D7#$C9#$CD' '#$D2#$A6#$D7#$CE#$C5#$CD' '#$D5' '#$D3#$D0#$C9#$D3#$CB#$D5'',
        (Wm.AccessId <> 0) and (Wm.AccessDlg.Ctl[1].Sel = Ord(arFiles)) and
        (Wm.AccessDlg.Ctl[2].Sel = Ord(alNone)));
  Wm.AccessDlg.Result := 2;
  WmAccessTake(Wm, Dmg);
  Check(#$C4#$CF#$D3#$D4#$D5#$D0': "'#$FA#$C1#$CB#$D2#$C9#$D4#$C9'" '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$D7#$A6#$CB#$CE#$CF'', Wm.AccessId = 0);
  Wm.AccessApply := False;
  AccessFull(AgentProfile);
end;

{ Годинник ╕ розкладка в доку, видим╕сть дока й стор╕нка "Док". }
procedure DockTraySelfTest;
var
  Wm: TWm;
  F: TFrame;
  Dmg: TRegion;
  P: TPrefs;
  X, Ink: LongInt;

  function RowInk(Y0, Y1: LongInt): LongInt;
  var
    PX, PY: LongInt;
  begin
    Result := 0;
    for PY := Y0 to Y1 do
      for PX := 420 to 479 do
        if FrameGet(F, PX, PY) then
          Inc(Result);
  end;

begin
  DockApply(dockAlways, dockInfoDock, 1);
  WmInit(Wm, 480, 270);
  FrameInit(F, 480, 270);
  Wm.ClockText := '14:05';
  Dmg := nil;
  WmDockApply(Wm, Dmg);
  WmPaintAll(Wm, F);
  Check(#$C4#$CF#$CB': '#$D4#$C9#$D0#$CF#$D7#$CF' '#$D7#$C9#$C4#$CE#$CF' '#$DA#$C1#$D7#$D6#$C4#$C9'', Wm.DockOpen and Wm.DockPinned);
  Ink := RowInk(1, 9);
  Check(#$C4#$CF#$CB': '#$C7#$CF#$C4#$C9#$CE#$CE#$C9#$CB' '#$A6' '#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1' '#$D7' '#$C4#$CF#$CB#$D5', '#$D5' '#$D3#$D4#$D2#$A6#$DE#$C3#$A6' '#$D0#$D2#$C1#$D7#$CF#$D2#$D5#$DE' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF'', (Ink = 0) and (RowInk(259, 267) > 0));

  Dmg := nil;
  WmDockToggle(Wm, Dmg);
  WmPaintAll(Wm, F);
  Check(#$C4#$CF#$CB': '#$D3#$C8#$CF#$D7#$C1#$CE#$C9#$CA' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$C7#$CF#$C4#$C9#$CE#$CE#$C9#$CB' '#$A6' '#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$D5' '#$D7' '#$D3#$D4#$D2#$A6#$DE#$CB#$D5'', (not Wm.DockOpen) and (RowInk(1, 9) > 0));
  WmDockToggle(Wm, Dmg);

  Dmg := nil;
  WmPointerDown(Wm, 472, 262, Dmg);
  Check(#$C4#$CF#$CB': '#$CB#$CC#$C1#$C3' '#$D0#$CF' '#$C7#$CF#$C4#$C9#$CE#$CE#$C9#$CB#$D5' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' "'#$E4#$C1#$D4#$D5' '#$CA' '#$DE#$C1#$D3'"', Wm.ClockId <> 0);
  X := 480 - 5 - TextWidth('14:05') - 8 - TextWidth(LayoutName(LayoutCur)) + 2;
  Ink := LayoutCur;
  Dmg := nil;
  WmPointerDown(Wm, X, 262, Dmg);
  Check(#$C4#$CF#$CB': '#$CB#$CC#$C1#$C3' '#$D0#$CF' '#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$C3#$A6' '#$D0#$C5#$D2#$C5#$CD#$C9#$CB#$C1#$A4' '#$A7#$A7'', LayoutCur <> Ink);
  LayoutToggle;

  Dmg := nil;
  WmDockSettingsOpen(Wm, Dmg);
  Check(#$C4#$CF#$CB': '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$D0#$CF#$D4#$CF#$DE#$CE#$C9#$CA' '#$D7#$C9#$C2#$A6#$D2'', (Wm.DockId <> 0) and (Wm.DockDlg.Ctl[1].Sel = dockAlways) and
        (Wm.DockDlg.Ctl[3].Sel = dockInfoDock) and DlgChecked(Wm.DockDlg, 4));
  Wm.DockDlg.Ctl[1].Sel := dockAuto;
  Wm.DockDlg.Ctl[3].Sel := dockInfoBar;
  Wm.DockDlg.Result := 1;
  WmDockSettingsTake(Wm, Dmg);
  Check(#$C4#$CF#$CB': "'#$FA#$C1#$D3#$D4#$CF#$D3#$D5#$D7#$C1#$D4#$C9'" '#$C8#$CF#$D7#$C1#$A4' '#$C4#$CF#$CB' '#$A6' '#$D0#$D2#$CF#$D3#$C9#$D4#$D8' '#$DA#$C2#$C5#$D2#$C5#$C7#$D4#$C9'',
        (not Wm.DockPinned) and (DockShow = dockAuto) and (DockInfo = dockInfoBar) and Wm.DockDirty);

  PrefsCollect(P);
  DockApply(dockAlways, dockInfoDock, 0);
  Check(#$C4#$CF#$CB': '#$D7#$C9#$C2#$A6#$D2' '#$D0#$C5#$D2#$C5#$D6#$C9#$D7#$C1#$A4' '#$DA#$C1#$D0#$C9#$D3' '#$A6' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1'',
        (SettingsParse(SettingsSerialize(P), P) = '') and (P.DockShow = dockAuto) and (P.DockInfo = dockInfoBar) and
        (P.DockLayout = 1) and (SettingsParse('dock.show=7', P) <> ''));
  DockApply(dockAlways, dockInfoDock, 1);
end;

{ Безк╕нечний ст╕л (ADR 0020): зсув в╕кон, перетягування порожнього м╕сця, повернення, показ в╕кна
  з дока, стр╕чка зверху. }
procedure DeskSelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  X0, Y0, N: LongInt;
  Top: LongInt;

  procedure Send(Kind, PX, PY: LongInt);
  begin
    SetLength(Dmg, 0);
    CoreHandle(Wm, Reg, MakeMouse(Kind, PX, PY), Dmg);
    if Length(Dmg) > 0 then
      WmPaint(Wm, F, Dmg);
  end;

begin
  BuildShowcase(Wm, F);
  FrameInitScaled(G, ShowcaseWidth, ShowcaseHeight, 1);
  RegInit(Reg);
  RegisterStandard(Reg);
  Top := Wm.Count - 1;
  X0 := Wm.Win[Top].X;
  Y0 := Wm.Win[Top].Y;
  SetLength(Dmg, 0);
  WmPan(Wm, 40, -25, Dmg);
  Check(#$D3#$D4#$A6#$CC': '#$DA#$D3#$D5#$D7' '#$D0#$C5#$D2#$C5#$CE#$CF#$D3#$C9#$D4#$D8' '#$D7#$A6#$CB#$CE#$C1' '#$CA' '#$DA#$C1#$D0#$C9#$D3#$D5#$A4' '#$D0#$CF#$CC#$CF#$D6#$C5#$CE#$CE#$D1' '#$CF#$C7#$CC#$D1#$C4#$D5'',
        (Wm.Win[Top].X = X0 + 40) and (Wm.Win[Top].Y = Y0 - 25) and (Wm.ViewX = -40) and (Wm.ViewY = 25));
  WmPanHome(Wm, Dmg);
  Check(#$D3#$D4#$A6#$CC': "'#$CE#$C1' '#$CD#$A6#$D3#$C3#$C5'" '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$D7#$A6#$CB#$CE#$C1' '#$CA' '#$CF#$C7#$CC#$D1#$C4'',
        (Wm.Win[Top].X = X0) and (Wm.Win[Top].Y = Y0) and (Wm.ViewX = 0) and (Wm.ViewY = 0));
  { тягнемо порожн╓ м╕сце: в╕кна ╖дуть разом }
  N := 0;
  while (N < ShowcaseWidth) and (WmTopAt(Wm, N, ShowcaseHeight - 3) >= 0) do
    Inc(N);
  Send(evMouseMove, N, ShowcaseHeight - 3);
  Send(evMouseDown, N, ShowcaseHeight - 3);
  Send(evMouseMove, N + 30, ShowcaseHeight - 3 - 12);
  Send(evMouseUp, N + 30, ShowcaseHeight - 3 - 12);
  Check(#$D3#$D4#$A6#$CC': '#$D0#$C5#$D2#$C5#$D4#$D1#$C7#$D5#$D7#$C1#$CE#$CE#$D1' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$C7#$CF' '#$CD#$A6#$D3#$C3#$D1' '#$DA#$D3#$D5#$D7#$C1#$A4' '#$D7#$A6#$CB#$CE#$C1' '#$CE#$C1' '#$D4#$D5' '#$D3#$C1#$CD#$D5' '#$D7#$A6#$C4#$D3#$D4#$C1#$CE#$D8'',
        (Wm.Win[Top].X = X0 + 30) and (Wm.Win[Top].Y = Y0 - 12) and (not Wm.Panning));
  WmPaintAll(Wm, G);
  Check(#$D3#$D4#$A6#$CC': '#$D0#$A6#$D3#$CC#$D1' '#$DA#$D3#$D5#$D7#$D5' '#$DE#$C1#$D3#$D4#$CB#$CF#$D7#$C5' '#$D0#$C5#$D2#$C5#$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D0#$CF#$D7#$CE#$C9#$CD'', SameFrames(F, G));
  WmPanHome(Wm, Dmg);
  { далеко: в╕кно поза екраном, його не ч╕па╓ зм╕на розм╕ру екрана }
  WmPan(Wm, 5000, 3000, Dmg);
  WmResize(Wm, ShowcaseWidth - 100, ShowcaseHeight - 50);
  Check(#$D3#$D4#$A6#$CC': '#$D7#$A6#$CB#$CE#$CF' '#$C4#$C1#$CC#$C5#$CB#$CF' '#$D7#$A6#$C4' '#$C5#$CB#$D2#$C1#$CE#$C1' '#$CE#$C5' '#$D7#$D4#$D1#$C7#$D5#$A4#$D4#$D8#$D3#$D1' '#$CE#$C1#$DA#$C1#$C4' '#$D0#$D2#$C9' '#$DA#$CD#$A6#$CE#$A6' '#$D2#$CF#$DA#$CD#$A6#$D2#$D5'', Wm.Win[Top].X = X0 + 5000);
  WmResize(Wm, ShowcaseWidth, ShowcaseHeight);
  { д╕стати в╕кно: показ переносить ст╕л так, щоб воно було посередин╕ }
  WmReveal(Wm, Top, Dmg);
  Check(#$D3#$D4#$A6#$CC': '#$D0#$CF#$CB#$C1#$DA' '#$D7#$A6#$CB#$CE#$C1' '#$D3#$D4#$C1#$D7#$C9#$D4#$D8' '#$CA#$CF#$C7#$CF' '#$D0#$CF#$D7#$CE#$A6#$D3#$D4#$C0' '#$CE#$C1' '#$C5#$CB#$D2#$C1#$CE'',
        (Wm.Win[Top].X >= 0) and (Wm.Win[Top].Y >= MenuBarH) and
        (Wm.Win[Top].X + Wm.Win[Top].W <= ShowcaseWidth) and (Wm.Win[Top].Y + Wm.Win[Top].H <= ShowcaseHeight));
  WmPanHome(Wm, Dmg);
  Check(#$D3#$D4#$A6#$CC': '#$D0#$A6#$D3#$CC#$D1' '#$D0#$CF#$CB#$C1#$DA#$D5' '#$CA' "'#$CE#$C1' '#$CD#$A6#$D3#$C3#$C5'" '#$D7#$A6#$CB#$CE#$CF' '#$D3#$D4#$CF#$A7#$D4#$D8' '#$D4#$C1#$CD', '#$C4#$C5' '#$D3#$D4#$CF#$D1#$CC#$CF'',
        (Wm.Win[Top].X = X0) and (Wm.Win[Top].Y = Y0));
  { в╕кна, зсунут╕ над стр╕чку, ╖╖ не затирають }
  WmPan(Wm, 0, -(Y0 + 5), Dmg);
  WmPaintAll(Wm, G);
  Check(#$D3#$D4#$A6#$CC': '#$CE#$C9#$D6#$CE#$D1' '#$D2#$C9#$D3#$CB#$C1' '#$D3#$D4#$D2#$A6#$DE#$CB#$C9' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$C3#$A6#$CC#$CF#$C0', '#$CE#$C1#$D7#$A6#$D4#$D8' '#$CB#$CF#$CC#$C9' '#$D7#$A6#$CB#$CE#$CF' '#$DA#$D3#$D5#$CE#$D5#$D4#$CF' '#$D7#$C9#$DD#$C5' '#$CE#$C5#$A7'',
        FrameGet(G, 5, MenuBarH) and FrameGet(G, ShowcaseWidth - 5, MenuBarH));
  WmPanHome(Wm, Dmg);
end;

{ Орнамент SENS: зворотне в╕дображення точки в трит да╓ ту саму картинку, що пряме малювання орб╕т у
  переглядач╕ SENS (еталон: Python-порт алгоритму SornRasterRenderer, числа нижче зв╕дти). }
procedure OrnamentSelfTest;
var
  Side, N, X, Y, T: LongInt;
  C0, C1, C2: Int64;
  H: QWord;
  Wm: TWm;
  F, G: TFrame;
  Dmg: TRegion;
begin
  Side := OrnamentSide;
  N := Side div 2;
  Check(#$CF#$D2#$CE#$C1#$CD#$C5#$CE#$D4': '#$D1#$C4#$D2#$CF' '#$CB#$CF#$CD#$D0#$A6#$CC#$D1#$D4#$CF#$D2#$C1' SENS '#$CD#$C1#$A4' 185930 '#$D4#$D2#$C9#$D4#$A6#$D7' '#$A6' '#$D3#$D4#$CF#$D2#$CF#$CE#$D5' 1220',
        (OrnamentTritCount = 185930) and (Side = 1220));
  C0 := 0; C1 := 0; C2 := 0;
  H := QWord($CBF29CE484222325);
  for Y := 0 to Side - 1 do
    for X := 0 to Side - 1 do
    begin
      T := OrnamentTritAt(X, Y);
      case T of
        0: Inc(C0);
        1: Inc(C1);
      else
        Inc(C2);
      end;
      H := (H xor QWord(T)) * QWord($100000001B3);
    end;
  Check(#$CF#$D2#$CE#$C1#$CD#$C5#$CE#$D4': '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$DE#$CF#$D2#$CE#$C9#$C8', '#$DE#$C5#$D2#$D7#$CF#$CE#$C9#$C8' '#$A6' '#$C2#$A6#$CC#$C9#$C8' '#$D4#$CF#$DE#$CF#$CB' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$C5#$D4#$C1#$CC#$CF#$CE#$CF#$CD'',
        (C0 = 641888) and (C1 = 558972) and (C2 = 287540));
  Check(#$CF#$D2#$CE#$C1#$CD#$C5#$CE#$D4': FNV-1a '#$D5#$D3#$A6#$A4#$A7' '#$CB#$C1#$D2#$D4#$C9#$CE#$CB#$C9' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$C5#$D4#$C1#$CC#$CF#$CE#$CF#$CD'', H = QWord($5B40AFF0DE93B191));
  Check(#$CF#$D2#$CE#$C1#$CD#$C5#$CE#$D4': '#$D7#$C9#$C2#$D2#$C1#$CE#$A6' '#$D4#$CF#$DE#$CB#$C9' '#$DA#$C2#$A6#$C7#$C1#$C0#$D4#$D8#$D3#$D1' '#$DA' '#$C5#$D4#$C1#$CC#$CF#$CE#$CF#$CD'',
        (OrnamentTritAt(610, 610) = OrnRed) and (OrnamentTritAt(611, 610) = OrnBlack) and
        (OrnamentTritAt(700, 650) = OrnWhite) and (OrnamentTritAt(300, 900) = OrnBlack) and
        (OrnamentTritAt(1000, 100) = OrnWhite) and (OrnamentTritAt(-1, 5) = OrnWhite));
  Check(#$CF#$D2#$CE#$C1#$CD#$C5#$CE#$D4': '#$D0#$CC#$CF#$DD#$C9#$CE#$C1' '#$D7#$A6#$C4#$C2#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1' '#$D7#$A6#$C4' '#$CB#$D2#$C1#$A7#$D7' '#$C2#$C5#$DA' '#$DB#$D7#$A6#$D7'',
        (OrnamentTritWorld(0, 0) = OrnamentTritAt(N, N)) and
        (OrnamentTritWorld(-N - 1, 0) = OrnamentTritWorld(-N, 0)));
  WmInit(Wm, 200, 120);
  Wm.BgMode := bgOrnament;
  Wm.Zoom := 10;
  FrameInit(F, 200, 120);
  FrameInit(G, 200, 120);
  WmPaintAll(Wm, F);
  WmPaintReference(Wm, G);
  Check(#$CF#$D2#$CE#$C1#$CD#$C5#$CE#$D4': '#$C6#$CF#$CE' '#$CD#$C1#$CC#$C0#$A4#$D4#$D8#$D3#$D1' '#$CF#$C4#$CE#$C1#$CB#$CF#$D7#$CF' '#$D7' '#$D0#$CF#$D7#$CE#$CF#$CD#$D5' '#$CA' '#$C5#$D4#$C1#$CC#$CF#$CE#$CE#$CF#$CD#$D5' '#$D0#$D2#$CF#$C8#$CF#$C4#$A6'', SameFrames(F, G));
  Check(#$CF#$D2#$CE#$C1#$CD#$C5#$CE#$D4': '#$D2#$A6#$D7#$C5#$CE#$D8' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2#$D5' '#$C4#$A6#$A4' '#$CE#$C1' '#$CF#$D2#$CE#$C1#$CD#$C5#$CE#$D4#$A6'', WmZoomEff(Wm) = 10);
  WmZoomBy(Wm, -3, Dmg);
  Check(#$CF#$D2#$CE#$C1#$CD#$C5#$CE#$D4': "'#$E2#$CC#$C9#$D6#$DE#$C5'" '#$DA#$CD#$A6#$CE#$C0#$A4' '#$D2#$A6#$D7#$C5#$CE#$D8'', Wm.Zoom = 7);
end;

{ Фон-галактика й "Зерно": яскрав╕сть, р╕вн╕ масштабу, позитив ╕ негатив, зор╕, стор╕нки. }
{ "Про систему": кл╕к по вишн╕ в╕дкрива╓ в╕кно; ан╕мац╕я зупиня╓ться за перекриттям ╕ закриттям. }
procedure AboutSelfTest;
var
  Wm: TWm;
  Fa, Fb: TFrame;
  Dmg: TRegion;
  X, Y, Diff, AboutIndex, InitialFrame, InitialCount, OldLayout: LongInt;
  Info: TAboutInfo;
begin
  OldLayout := LayoutCur;
  LayoutCur := LayoutUk;
  WmInit(Wm, 320, 200);
  Wm.DisplayScale := 3;
  Wm.StartUs := FtNowUs;
  WmAboutInfo(Wm, Info);
  Check(#$D0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5': '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$D7#$A6#$C4#$CF#$CD#$CF#$D3#$D4#$C5#$CA' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$D7#$C5#$D2#$D3#$A6#$C0' '#$D0#$C1#$CB#$C5#$D4#$C1'', Info.Version = '0.1.0');
  Check(#$D0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5': '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$D7#$A6#$C4#$CF#$CD#$CF#$D3#$D4#$C5#$CA' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$CC#$CF#$C7#$A6#$DE#$CE#$C5' '#$D0#$CF#$CC#$CF#$D4#$CE#$CF'', Info.Canvas = '320x200');
  Check(#$D0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5': '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$D7#$A6#$C4#$CF#$CD#$CF#$D3#$D4#$C5#$CA' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$C6#$C1#$CB#$D4#$C9#$DE#$CE#$C9#$CA' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2'', Info.Scale = 'x3');
  Check(#$D0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5': '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$D7#$A6#$C4#$CF#$CD#$CF#$D3#$D4#$C5#$CA' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$C6#$A6#$DA#$C9#$DE#$CE#$C9#$CA' '#$D2#$C5#$D6#$C9#$CD' '#$CB#$CC#$C1#$D7#$A6#$DB'',
    Info.KeyboardMode = #$E6#$A6#$DA#$C9#$DE#$CE#$A6' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6'');
  Check(#$D0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5': '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$D7#$A6#$C4#$CF#$CD#$CF#$D3#$D4#$C5#$CA' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$D0#$CF#$D4#$CF#$DE#$CE#$D5' '#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$D5'', Info.Keyboard = #$F5#$EB#$F2'');
  Check(#$D0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5': '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$D7#$A6#$C4#$CF#$CD#$CF#$D3#$D4#$C5#$CA' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$DE#$C1#$D3' '#$D2#$CF#$C2#$CF#$D4#$C9'', Info.Uptime <> '');
  SetLength(Dmg, 0);
  Check(#$D0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5': '#$CE#$C1' '#$D3#$D4#$C1#$D2#$D4#$A6' '#$D7#$A6#$CB#$CE#$C1' '#$CE#$C5#$CD#$C1#$A4'', Wm.AboutId = 0);
  WmAboutTick(Wm, Dmg);
  Check(#$D0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5': '#$C2#$C5#$DA' '#$D7#$A6#$CB#$CE#$C1' '#$CE#$C5#$CD#$C1#$A4' '#$CE#$A6' '#$CB#$C1#$C4#$D2#$D5', '#$CE#$A6' '#$D0#$CF#$DB#$CB#$CF#$C4#$D6#$C5#$CE#$CE#$D1'', Length(Dmg) = 0);
  WmPointerDown(Wm, 20, 3, Dmg);
  Check(#$D0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5': '#$CB#$CC#$A6#$CB' '#$D0#$CF#$DA#$C1' '#$D7#$C9#$DB#$CE#$C5#$C0' '#$CE#$C5' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$D7#$A6#$CB#$CE#$CF'', Wm.AboutId = 0);
  SetLength(Dmg, 0);

  WmPointerDown(Wm, 5, 3, Dmg);
  Check(#$D0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5': '#$CB#$CC#$A6#$CB' '#$D0#$CF' '#$D7#$C9#$DB#$CE#$A6' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$D7#$A6#$CB#$CE#$CF'',
    (Wm.AboutId <> 0) and (Wm.Count = 1) and
    (Wm.Win[Wm.Count - 1].Kind = 9) and
    (Wm.Win[Wm.Count - 1].Title = #$F0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5''));
  InitialCount := Wm.Count;
  WmPointerDown(Wm, 5, 3, Dmg);
  Check(#$D0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5': '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C9#$CA' '#$CB#$CC#$A6#$CB' '#$D0#$A6#$C4#$CE#$A6#$CD#$C1#$A4' '#$D4#$C5' '#$D3#$C1#$CD#$C5' '#$D7#$A6#$CB#$CE#$CF'', Wm.Count = InitialCount);

  AboutIndex := Wm.Count - 1;
  Wm.Win[AboutIndex].AnimFrame := 0;
  SetLength(Dmg, 0);
  WmAboutTick(Wm, Dmg);
  Check(#$D0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5': '#$D7#$C9#$C4#$C9#$CD#$C5' '#$D0#$C5#$D2#$C5#$C4#$CE#$A4' '#$D7#$A6#$CB#$CE#$CF' '#$C1#$CE#$A6#$CD#$D5#$A4#$D4#$D8#$D3#$D1'',
    (Wm.Win[AboutIndex].AnimFrame = 1) and (Length(Dmg) > 0));

  WmMinimizeTop(Wm, Dmg);
  InitialFrame := Wm.Win[0].AnimFrame;
  SetLength(Dmg, 0);
  WmAboutTick(Wm, Dmg);
  Check(#$D0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5': '#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$C5' '#$D7#$A6#$CB#$CE#$CF' '#$CE#$C5' '#$C1#$CE#$A6#$CD#$D5#$A4#$D4#$D8#$D3#$D1'',
    Wm.Win[0].Minimized and (Wm.Win[0].AnimFrame = InitialFrame) and (Length(Dmg) = 0));
  WmAboutOpen(Wm, Dmg);
  Check(#$D0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5': '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1' '#$D7#$A6#$C4#$CE#$CF#$D7#$CC#$C0#$A4' '#$D4#$C5' '#$D3#$C1#$CD#$C5' '#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$C5' '#$D7#$A6#$CB#$CE#$CF'',
    (Wm.Count = 1) and (Wm.AboutId = Wm.Win[0].Id) and not Wm.Win[0].Minimized);
  SetLength(Dmg, 0);
  WmAboutTick(Wm, Dmg);
  Check(#$D0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5': '#$D7#$A6#$C4#$CE#$CF#$D7#$CC#$C5#$CE#$C5' '#$D7#$A6#$CB#$CE#$CF' '#$DA#$CE#$CF#$D7#$D5' '#$C1#$CE#$A6#$CD#$D5#$A4#$D4#$D8#$D3#$D1'',
    (Wm.Win[0].AnimFrame = InitialFrame + 1) and (Length(Dmg) > 0));

  Wm.Win[AboutIndex].AnimFrame := 0;
  FrameInit(Fa, 320, 200);
  WmPaintAll(Wm, Fa);
  Wm.Win[AboutIndex].AnimFrame := 3;
  FrameInit(Fb, 320, 200);
  WmPaintAll(Wm, Fb);
  Diff := 0;
  for Y := 0 to 199 do
    for X := 0 to 319 do
      if FrameGet(Fa, X, Y) <> FrameGet(Fb, X, Y) then
        Inc(Diff);
  Check(#$D0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5': '#$CB#$C1#$C4#$D2#$C9' '#$D4#$CF#$D2#$D4#$C1' '#$D3#$D0#$D2#$C1#$D7#$C4#$A6' '#$D7#$A6#$C4#$D2#$A6#$DA#$CE#$D1#$C0#$D4#$D8#$D3#$D1'', (Diff > 4) and (Diff < 200));

  WmAdd(Wm, 72, 50, 90, 70, 1, #$F0#$C5#$D2#$C5#$CB#$D2#$C9#$D4#$D4#$D1'');
  AboutIndex := 0;
  InitialFrame := Wm.Win[AboutIndex].AnimFrame;
  SetLength(Dmg, 0);
  WmAboutTick(Wm, Dmg);
  Check(#$D0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5': '#$DA#$C1' '#$A6#$CE#$DB#$C9#$CD' '#$D7#$A6#$CB#$CE#$CF#$CD' '#$C1#$CE#$A6#$CD#$C1#$C3#$A6#$D1' '#$DA#$D5#$D0#$C9#$CE#$C5#$CE#$C1'',
    (Wm.Win[AboutIndex].AnimFrame = InitialFrame) and (Length(Dmg) = 0));

  WmCloseTop(Wm, Dmg);
  SetLength(Dmg, 0);
  WmAboutTick(Wm, Dmg);
  Check(#$D0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5': '#$D0#$A6#$D3#$CC#$D1' '#$DA#$CE#$D1#$D4#$D4#$D1' '#$D0#$C5#$D2#$C5#$CB#$D2#$C9#$D4#$D4#$D1' '#$C1#$CE#$A6#$CD#$C1#$C3#$A6#$D1' '#$D0#$CF#$CE#$CF#$D7#$CC#$C0#$A4#$D4#$D8#$D3#$D1'',
    (Wm.Win[0].AnimFrame = InitialFrame + 1) and (Length(Dmg) > 0));

  WmCloseTop(Wm, Dmg);
  SetLength(Dmg, 0);
  WmAboutTick(Wm, Dmg);
  Check(#$D0#$D2#$CF' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5': '#$D0#$A6#$D3#$CC#$D1' '#$DA#$C1#$CB#$D2#$C9#$D4#$D4#$D1' '#$D7#$A6#$CB#$CE#$C1' '#$D4#$C1#$CA#$CD#$C5#$D2' '#$CF#$DE#$C9#$DD#$C1#$A4' Id '#$A6' '#$CE#$C5' '#$CD#$C1#$CC#$C0#$A4'',
    (Wm.AboutId = 0) and (Length(Dmg) = 0));
  LayoutCur := OldLayout;
end;

procedure GalaxySelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Dmg: TRegion;
  X, Y, Lit1, Lit2, Diff, I, Cnt, CX, CY, N, SX, SY: LongInt;
  EvS: TEvent;
  A, B: Boolean;
  P: TPrefs;
  Cell, Cell2: array[0..1] of TStar;
  Near: array[0..7] of TStar;
  S: TStar;
  Ok: Boolean;
  Seed0, Sum1, Sum2: Int64;
begin
  Seed0 := SeedValue;
  Check(#$C7#$C1#$CC#$C1#$CB#$D4#$C9#$CB#$C1': '#$C3#$C5#$CE#$D4#$D2' '#$D1#$D3#$CB#$D2#$C1#$D7#$A6#$DB#$C9#$CA' '#$DA#$C1' '#$C4#$C9#$D3#$CB', '#$C4#$C9#$D3#$CB' '#$DA#$C1' '#$D0#$CF#$D2#$CF#$D6#$CE#$C5#$DE#$D5'',
        (GalaxyLum(0, 0) > GalaxyLum(12, 0)) and (GalaxyLum(12, 0) > GalaxyLum(80, 80)));
  Check(#$C7#$C1#$CC#$C1#$CB#$D4#$C9#$CB#$C1': '#$DA#$C1' '#$CB#$D2#$C1#$A4#$CD' '#$C4#$C9#$D3#$CB#$C1' ('#$C2#$CC#$C9#$DA#$D8#$CB#$CF' 15,5 '#$CB#$D0#$CB') '#$CD#$C1#$CA#$D6#$C5' '#$D4#$C5#$CD#$CE#$CF'', GalaxyLum(24, 0) < 0.05);
  Check(#$C7#$C1#$CC#$C1#$CB#$D4#$C9#$CB#$C1': '#$D1#$D3#$CB#$D2#$C1#$D7#$A6#$D3#$D4#$D8' '#$CF#$C2#$CD#$C5#$D6#$C5#$CE#$C1' '#$CA' '#$CE#$C5#$D7#$A6#$C4''''#$A4#$CD#$CE#$C1'',
        (GalaxyLum(0, 0) <= 1.6 + 1E-9) and (GalaxyLum(100, -100) >= 0));
  Check(#$C7#$C1#$CC#$C1#$CB#$D4#$C9#$CB#$C1': '#$CB#$D2#$C1#$CA' '#$C4#$C9#$D3#$CB#$C1' '#$CC#$C5#$D6#$C9#$D4#$D8' '#$CE#$C1' '#$CD#$C5#$D6#$A6' '#$D3#$D4#$CF#$CC#$D5' (15,5 '#$CB#$D0#$CB' '#$C3#$C5' 10^9 '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7')',
        Abs(15.5 * PxPerKpc - 1000000000) < 1000);
  Check(#$C7#$C1#$CC#$C1#$CB#$D4#$C9#$CB#$C1': '#$D3#$D1#$CA#$D7#$CF' '#$DA#$C2#$CC#$C9#$DA#$D8#$CB#$C1' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C5', '#$D7#$A6#$C4#$C4#$C1#$CC#$A6#$CB' '#$D0#$CF#$D7#$CE#$C5', '#$CD#$A6#$D6' '#$CE#$C9#$CD#$C9' '#$DA#$D2#$CF#$D3#$D4#$C1#$A4'',
        (GalaxyFog(0) = 0) and (GalaxyFog(ZoomMax) = 1) and (GalaxyFog(10) > 0) and (GalaxyFog(10) < GalaxyFog(14)));
  A := GalaxyLitAt(100, -40, 21); B := GalaxyLitAt(100, -40, 21);
  Check(#$C7#$C1#$CC#$C1#$CB#$D4#$C9#$CB#$C1': '#$D4#$C1' '#$D3#$C1#$CD#$C1' '#$D4#$CF#$DE#$CB#$C1' '#$DA#$C1#$D7#$D6#$C4#$C9' '#$C4#$C1#$A4' '#$D4#$CF#$CA' '#$D3#$C1#$CD#$C9#$CA' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8'', A = B);
  Lit1 := 0; Lit2 := 0;
  for Y := -40 to 39 do
    for X := -40 to 39 do
    begin
      if GalaxyLitAt(X, Y, 21) then Inc(Lit1);
      if GalaxyLitAt(X + 900, Y + 900, 21) then Inc(Lit2);
    end;
  Check(#$C7#$C1#$CC#$C1#$CB#$D4#$C9#$CB#$C1': '#$DA#$C4#$C1#$CC#$C5#$CB#$D5' '#$D1#$C4#$D2#$CF' '#$D3#$D7#$A6#$D4#$CC#$A6#$DB#$C5' '#$DA#$C1' '#$C4#$C1#$CC#$C5#$CB#$C5' '#$D0#$CF#$CC#$C5'', Lit1 > Lit2 * 5);
  Lit1 := 0;
  for Y := -40 to 39 do
    for X := -40 to 39 do
      if GalaxyLitAt(X + 1000, Y + 1000, 0) then Inc(Lit1);
  Check(#$C7#$C1#$CC#$C1#$CB#$D4#$C9#$CB#$C1': '#$DA#$C2#$CC#$C9#$DA#$D8#$CB#$C1' '#$D4#$CC#$CF' '#$D0#$CF#$D2#$CF#$D6#$CE#$A4' ('#$DA#$CF#$D2#$A6' '#$CF#$CB#$D2#$C5#$CD#$CF', '#$D3#$D1#$CA#$D7#$C1' '#$CE#$C5#$CD#$C1')', Lit1 = 0);
  Check(#$C7#$C1#$CC#$C1#$CB#$D4#$C9#$CB#$C1': '#$CE#$CF#$CD#$C5#$D2' '#$C6#$CF#$CE#$D5' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', (not BgApply(9, False)) and BgApply(1, True) and BgNegative);
  BgApply(1, False);
  WmInit(Wm, 480, 270);
  Check(#$C7#$C1#$CC#$C1#$CB#$D4#$C9#$CB#$C1': '#$D5' '#$C7#$CF#$CC#$A6#$CA' '#$D3#$C3#$C5#$CE#$A6' '#$C6#$CF#$CE' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$D7#$A6#$DA#$C5#$D2#$D5#$CE#$CB#$CF#$CD' ('#$C5#$D4#$C1#$CC#$CF#$CE#$C9' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$C0#$D4#$D8#$D3#$D1')',
        (Wm.BgMode = bgPattern) and (WmZoomEff(Wm) = 0));
  Check(#$C7#$C1#$CC#$C1#$CB#$D4#$C9#$CB#$C1': '#$CF#$C7#$CC#$D1#$C4' '#$D0#$CF#$DE#$C9#$CE#$C1#$A4#$D4#$D8#$D3#$D1' '#$D7' '#$C3#$C5#$CE#$D4#$D2#$A6' '#$CE#$C1' '#$CE#$C1#$CA#$C4#$C1#$CC#$D8#$DB#$CF#$CD#$D5' '#$D2#$A6#$D7#$CE#$A6'',
        (Wm.CamX = 0) and (Wm.CamY = 0) and (Wm.Zoom = ZoomHome));
  FrameInit(F, 480, 270);
  FrameInit(G, 480, 270);
  Wm.BgMode := bgGalaxy;
  Check(#$C7#$C1#$CC#$C1#$CB#$D4#$C9#$CB#$C1': '#$D5' '#$C7#$C1#$CC#$C1#$CB#$D4#$C9#$C3#$A6' '#$C4#$A6#$A4' '#$D2#$A6#$D7#$C5#$CE#$D8' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2#$D5'', WmZoomEff(Wm) = ZoomHome);
  WmPaintAll(Wm, F);
  Wm.BgNegative := True;
  WmPaintAll(Wm, G);
  Diff := 0;
  for Y := 20 to 260 do
    for X := 0 to 479 do
      if FrameGet(F, X, Y) = FrameGet(G, X, Y) then
        Inc(Diff);
  Check(#$C7#$C1#$CC#$C1#$CB#$D4#$C9#$CB#$C1': '#$CE#$C5#$C7#$C1#$D4#$C9#$D7' '#$C3#$C5' '#$D4#$CF#$DE#$CE#$C1' '#$A6#$CE#$D7#$C5#$D2#$D3#$A6#$D1' '#$D0#$CF#$DA#$C9#$D4#$C9#$D7#$D5' '#$D0#$A6#$C4' '#$D3#$D4#$D2#$A6#$DE#$CB#$CF#$C0' '#$CD#$C5#$CE#$C0'', Diff = 0);
  Wm.BgNegative := False;
  { зсув на 7 точок екрана: камера ╖де на 7·2^Z п╕ксел╕в св╕ту, картинка на 7 точок }
  WmPaintAll(Wm, F);
  SetLength(Dmg, 0);
  WmPan(Wm, 7, 0, Dmg);
  Check(#$C7#$C1#$CC#$C1#$CB#$D4#$C9#$CB#$C1': '#$DA#$D3#$D5#$D7' '#$CE#$C1' 7 '#$D4#$CF#$DE#$CF#$CB' '#$DA#$D3#$D5#$D7#$C1#$A4' '#$CB#$C1#$CD#$C5#$D2#$D5' '#$CE#$C1' 7'#$9E'2^ZoomHome '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7' '#$D3#$D7#$A6#$D4#$D5'', Wm.CamX = -7 * (Int64(1) shl ZoomHome));
  WmPaint(Wm, G, Dmg);
  Diff := 0;
  for Y := 20 to 260 do
    for X := 7 to 100 do
      if FrameGet(F, X - 7, Y) <> FrameGet(G, X, Y) then
        Inc(Diff);
  Check(#$C7#$C1#$CC#$C1#$CB#$D4#$C9#$CB#$C1': '#$C6#$CF#$CE' '#$A7#$C4#$C5' '#$D2#$C1#$DA#$CF#$CD' '#$DA#$A6' '#$D3#$D4#$CF#$CC#$CF#$CD' ('#$DA#$D3#$D5#$D7' '#$CE#$C1' 7 '#$D4#$CF#$DE#$CF#$CB' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$D4#$CF#$DE#$CB#$C1' '#$D7' '#$D4#$CF#$DE#$CB#$D5')', Diff = 0);
  WmZoomBy(Wm, -21, Dmg);
  Check(#$CD#$C1#$D3#$DB#$D4#$C1#$C2': '#$CD#$C5#$D6#$A6' 0..ZoomMax', (Wm.Zoom = 0));
  WmZoomBy(Wm, 100, Dmg);
  Check(#$CD#$C1#$D3#$DB#$D4#$C1#$C2': '#$CE#$C5' '#$C4#$C1#$CC#$A6' '#$DA#$C1' ZoomMax', Wm.Zoom = ZoomMax);
  WmGoTo(Wm, 0, 0, 0, Dmg);
  WmPan(Wm, 3, 0, Dmg);
  Check(#$CD#$C1#$D3#$DB#$D4#$C1#$C2': '#$CE#$C1' '#$D2#$A6#$D7#$CE#$A6' 0 '#$D4#$CF#$DE#$CB#$C1' '#$C5#$CB#$D2#$C1#$CE#$C1' '#$C3#$C5' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8' '#$D3#$D7#$A6#$D4#$D5'', Wm.CamX = -3);
  WmGoTo(Wm, ViewMax, 0, ZoomMax, Dmg);
  WmPan(Wm, -1, 0, Dmg);
  Check(#$D3#$D4#$A6#$CC': '#$C4#$C1#$CC#$A6' '#$DA#$C1' ViewMax '#$CB#$C1#$CD#$C5#$D2#$C1' '#$CE#$C5' '#$A7#$C4#$C5'', Wm.CamX = ViewMax);
  WmGoTo(Wm, 5 * ViewMax, 0, 3, Dmg);
  Check(#$D3#$D4#$A6#$CC': '#$D0#$C5#$D2#$C5#$C8#$A6#$C4' '#$DA#$C1' '#$CD#$C5#$D6#$D5' '#$CF#$C2#$D2#$A6#$DA#$C1#$A4#$D4#$D8#$D3#$D1' '#$C4#$CF' '#$CD#$C5#$D6#$A6'', Wm.CamX = ViewMax);
  WmGoTo(Wm, 0, 0, ZoomMax, Dmg);
  { зор╕ "Зерна" }
  SeedApply(1);
  Cnt := 0;
  for CY := -50 to 50 do
    for CX := -50 to 50 do
      Cnt := Cnt + SeedCellStars(CX, CY, Cell);
  Check(#$DA#$C5#$D2#$CE#$CF': '#$D5' '#$D1#$C4#$D2#$A6' 101x101 '#$CB#$CC#$A6#$D4#$C9#$CE#$CF#$CB' '#$CB#$A6#$CC#$D8#$CB#$C1' '#$D4#$C9#$D3#$D1#$DE' '#$DA#$A6#$D2', '#$CE#$C5' '#$C2#$A6#$CC#$D8#$DB#$C5' '#$C4#$D7#$CF#$C8' '#$CE#$C1' '#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$D5'', (Cnt > 3000) and (Cnt <= 2 * 101 * 101));
  Check(#$DA#$C5#$D2#$CE#$CF': '#$DA#$C1' '#$CB#$D2#$C1#$A4#$CD' '#$C4#$C9#$D3#$CB#$C1' '#$DA#$A6#$D2' '#$CE#$C5#$CD#$C1'', SeedCellStars(40000, 0, Cell) = 0);
  Ok := False;
  for CX := 0 to 20 do
    if SeedCellStars(CX, 0, Cell) > 0 then
    begin
      N := SeedCellStars(CX, 0, Cell2);
      Ok := (N > 0) and (Cell[0].WX = Cell2[0].WX) and (Cell[0].WY = Cell2[0].WY) and (Cell[0].Name = Cell2[0].Name);
      Break;
    end;
  Check(#$DA#$C5#$D2#$CE#$CF': '#$D4#$C1' '#$D3#$C1#$CD#$C1' '#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$C1' '#$DA' '#$D4#$C9#$CD' '#$D3#$C1#$CD#$C9#$CD' '#$DA#$C5#$D2#$CE#$CF#$CD' '#$C4#$C1#$A4' '#$D4#$A6' '#$D3#$C1#$CD#$A6' '#$DA#$CF#$D2#$A6'', Ok);
  Sum1 := 0; Sum2 := 0;
  for CX := 0 to 40 do
  begin
    N := SeedCellStars(CX, 3, Cell);
    for I := 0 to N - 1 do Sum1 := Sum1 + Cell[I].WX + Cell[I].WY;
  end;
  SeedApply(2);
  for CX := 0 to 40 do
  begin
    N := SeedCellStars(CX, 3, Cell);
    for I := 0 to N - 1 do Sum2 := Sum2 + Cell[I].WX + Cell[I].WY;
  end;
  SeedApply(1);
  Check(#$DA#$C5#$D2#$CE#$CF': '#$A6#$CE#$DB#$C5' '#$DA#$C5#$D2#$CE#$CF' '#$C4#$C1#$A4' '#$A6#$CE#$DB#$D5' '#$C7#$C1#$CC#$C1#$CB#$D4#$C9#$CB#$D5'', Sum1 <> Sum2);
  Ok := True;
  for CX := -30 to 30 do
  begin
    N := SeedCellStars(CX, 2, Cell);
    for I := 0 to N - 1 do
    begin
      if (Length(Cell[I].Name) < 4) or (Pos(Cell[I].Cls, 'OBAFGKM') = 0) then Ok := False;
      if (SarInt64(Cell[I].WX, CellShift) <> CX) or (SarInt64(Cell[I].WY, CellShift) <> 2) then Ok := False;
    end;
  end;
  Check(#$DA#$C5#$D2#$CE#$CF': '#$D5' '#$DA#$CF#$D2#$A6' '#$CE#$C1#$DA#$D7#$C1', '#$CB#$CC#$C1#$D3' '#$A6#$DA' O B A F G K M '#$CA' '#$CD#$A6#$D3#$C3#$C5' '#$D7' '#$D3#$D7#$CF#$A7#$CA' '#$CB#$CC#$A6#$D4#$C9#$CE#$C3#$A6'', Ok);
  N := SeedNearest(0, 0, Near);
  Ok := N = 8;
  for I := 1 to N - 1 do
    if SeedDistPc10(Near[I], 0, 0) < SeedDistPc10(Near[I - 1], 0, 0) then Ok := False;
  Check(#$DA#$C5#$D2#$CE#$CF': '#$C2#$A6#$CC#$D1' '#$C3#$C5#$CE#$D4#$D2#$D5' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF' '#$D7#$A6#$D3#$A6#$CD' '#$CE#$C1#$CA#$C2#$CC#$C9#$D6#$DE#$C9#$C8' '#$DA#$A6#$D2' '#$D7#$A6#$C4' '#$CE#$C1#$CA#$C2#$CC#$C9#$D6#$DE#$CF#$A7'', Ok);
  Check(#$DA#$C5#$D2#$CE#$CF': '#$C4#$C1#$CC#$C5#$CB#$CF' '#$DA#$C1' '#$CB#$D2#$C1#$A4#$CD' '#$C4#$C9#$D3#$CB#$C1' '#$CE#$C1#$CA#$C2#$CC#$C9#$D6#$DE#$C9#$C8' '#$CE#$C5#$CD#$C1'', SeedNearest(2000000000, 0, Near) = 0);
  Check(#$DA#$C5#$D2#$CE#$CF': '#$DA#$C5#$D2#$CE#$CF' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', (not SeedApply(-1)) and (not SeedApply(Int64(SeedMax) + 1)) and SeedApply(1));
  { зор╕ на екран╕ }
  Wm.BgMode := bgGalaxy;
  N := SeedNearest(0, 0, Near);
  S := Near[0];
  SetLength(Dmg, 0);
  WmGoTo(Wm, S.WX, S.WY, 2, Dmg);
  WmPaintAll(Wm, F);
  CX := Wm.ScreenW div 2;
  CY := MenuBarH + (Wm.ScreenH - MenuBarH) div 2;
  Check(#$DA#$C5#$D2#$CE#$CF': '#$CE#$C1#$CA#$C2#$CC#$C9#$D6#$DE#$C1' '#$DA#$CF#$D2#$D1' '#$D3#$D4#$CF#$A7#$D4#$D8' '#$D0#$CF#$D3#$C5#$D2#$C5#$C4#$C9#$CE#$A6' '#$C5#$CB#$D2#$C1#$CE#$C1' '#$CA' '#$D3#$D7#$A6#$D4#$C9#$D4#$D8#$D3#$D1', '#$D0#$CF#$D2#$D5#$DE' '#$D4#$CC#$CF'',
        (FrameGet(F, CX, CY) <> FrameGet(F, CX - 3, CY + 3)) and (FrameGet(F, CX + 1, CY) = FrameGet(F, CX, CY)));
  SetLength(Dmg, 0);
  RgnAddRect(Dmg, MakeRect(CX - 20, CY - 20, CX + 60, CY + 20));
  FrameInit(G, 480, 270);
  WmPaintAll(Wm, G);
  Check(#$DA#$C5#$D2#$CE#$CF': '#$D0#$CF#$D7#$CE#$C5' '#$CA' '#$DE#$C1#$D3#$D4#$CB#$CF#$D7#$C5' '#$D0#$C5#$D2#$C5#$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1' '#$DA#$C2#$A6#$C7#$C1#$C0#$D4#$D8#$D3#$D1' '#$A6#$DA' '#$DA#$CF#$D2#$D1#$CD#$C9'',
        SameFrames(F, G));
  { стор╕нка "Зерно" }
  SetLength(Dmg, 0);
  WmGoTo(Wm, 0, 0, ZoomHome, Dmg);
  WmSeedOpen(Wm, Dmg);
  Check(#$DA#$C5#$D2#$CE#$CF': '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1', '#$D0#$CF#$CC#$C5' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$DA#$C5#$D2#$CE#$CF', '#$D5' '#$D3#$D0#$C9#$D3#$CB#$D5' '#$CE#$C1#$CA#$C2#$CC#$C9#$D6#$DE#$A6' '#$DA#$CF#$D2#$A6'',
        (Wm.SeedId <> 0) and (DlgFieldText(Wm.SeedDlg, 1) = IntToStr(SeedValue)) and (Wm.SeedNearN = 8));
  Wm.SeedDlg.Ctl[1].Text := '777';
  Wm.SeedDlg.Result := 1;
  WmSeedTake(Wm, Dmg);
  Check(#$DA#$C5#$D2#$CE#$CF': "'#$FA#$C1#$D3#$D4#$CF#$D3#$D5#$D7#$C1#$D4#$C9'" '#$CD#$A6#$CE#$D1#$A4' '#$DA#$C5#$D2#$CE#$CF', '#$D0#$D2#$CF#$D3#$C9#$D4#$D8' '#$DA#$C2#$C5#$D2#$C5#$C7#$D4#$C9' '#$CA' '#$CF#$CE#$CF#$D7#$CC#$C0#$A4' '#$D3#$D0#$C9#$D3#$CF#$CB'',
        (SeedValue = 777) and Wm.SeedDirty and (Wm.SeedId <> 0) and (DlgFieldText(Wm.SeedDlg, 1) = '777'));
  Wm.SeedDirty := False;
  Wm.SeedDlg.Ctl[1].Text := 'abc';
  Wm.SeedDlg.Result := 1;
  WmSeedTake(Wm, Dmg);
  Check(#$DA#$C5#$D2#$CE#$CF': '#$CE#$C5' '#$DE#$C9#$D3#$CC#$CF' '#$CE#$C5' '#$CD#$A6#$CE#$D1#$A4' '#$DA#$C5#$D2#$CE#$C1'', (SeedValue = 777) and (not Wm.SeedDirty));
  SeedApply(1);
  SetLength(Dmg, 0);
  WmSeedTake(Wm, Dmg);
  S := Wm.SeedNear[0];
  Wm.SeedDlg.Ctl[3].Sel := 0;
  Wm.SeedDlg.Result := 3;
  WmSeedTake(Wm, Dmg);
  Check(#$DA#$C5#$D2#$CE#$CF': "'#$F0#$C5#$D2#$C5#$CA#$D4#$C9'" '#$D3#$D4#$C1#$D7#$C9#$D4#$D8' '#$DA#$CF#$D2#$C0' '#$D0#$CF#$D3#$C5#$D2#$C5#$C4#$C9#$CE#$A6' '#$CE#$C1' '#$D2#$A6#$D7#$CE#$A6' 2',
        (Wm.CamX = S.WX) and (Wm.CamY = S.WY) and (Wm.Zoom = 2));
  Wm.SeedDlg.Result := 4;
  WmSeedTake(Wm, Dmg);
  Check(#$DA#$C5#$D2#$CE#$CF': "'#$E2#$CC#$C9#$D6#$DE#$C5'" '#$DA#$CD#$C5#$CE#$DB#$D5#$A4' '#$D2#$A6#$D7#$C5#$CE#$D8' '#$CE#$C1' 3, '#$CE#$C5' '#$CE#$C9#$D6#$DE#$C5' 0', Wm.Zoom = 0);
  Wm.SeedDlg.Result := 5;
  WmSeedTake(Wm, Dmg);
  Check(#$DA#$C5#$D2#$CE#$CF': "'#$E4#$C1#$CC#$A6'" '#$DA#$C2#$A6#$CC#$D8#$DB#$D5#$A4' '#$D2#$A6#$D7#$C5#$CE#$D8' '#$CE#$C1' 3', Wm.Zoom = 3);
  Wm.SeedDlg.Result := 2;
  WmSeedTake(Wm, Dmg);
  Check(#$DA#$C5#$D2#$CE#$CF': "'#$FA#$C1#$CB#$D2#$C9#$D4#$C9'" '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$D5'', Wm.SeedId = 0);
  WmPanHome(Wm, Dmg);
  Check(#$D3#$D4#$A6#$CC': "'#$EE#$C1' '#$CD#$A6#$D3#$C3#$C5'" '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$CB#$C1#$CD#$C5#$D2#$D5' '#$D7' '#$C3#$C5#$CE#$D4#$D2' '#$CE#$C1' '#$CE#$C1#$CA#$C4#$C1#$CC#$D8#$DB#$C9#$CA' '#$D2#$A6#$D7#$C5#$CE#$D8'',
        (Wm.CamX = 0) and (Wm.CamY = 0) and (Wm.Zoom = ZoomHome));
  { стор╕нка "Ст╕л" }
  WmDeskOpen(Wm, Dmg);
  Check(#$D3#$D4#$A6#$CC': '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1', '#$D5' '#$D3#$D0#$C9#$D3#$CB#$C1#$C8' '#$D0#$CF#$D4#$CF#$DE#$CE#$C9#$CA' '#$D7#$C9#$C2#$A6#$D2'',
        (Wm.DeskId <> 0) and (Wm.DeskDlg.Ctl[1].Sel = BgMode) and (Wm.DeskDlg.Ctl[3].Sel = 0));
  Wm.DeskDlg.Ctl[1].Sel := 0;
  Wm.DeskDlg.Ctl[3].Sel := 1;
  Wm.DeskDlg.Result := 1;
  WmDeskTake(Wm, Dmg);
  Check(#$D3#$D4#$A6#$CC': "'#$FA#$C1#$D3#$D4#$CF#$D3#$D5#$D7#$C1#$D4#$C9'" '#$D7#$A6#$C4#$C4#$C1#$A4' '#$D7#$C9#$C2#$A6#$D2', '#$D7#$A6#$CB#$CE#$CF' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1'',
        Wm.DeskApply and (Wm.DeskBgSel = 0) and (Wm.DeskViewSel = 1) and (Wm.DeskId <> 0));
  Wm.DeskApply := False;
  Check(#$D3#$D4#$A6#$CC': '#$D5' '#$D3#$D0#$C9#$D3#$CB#$D5' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2#$D5' '#$D7#$C9#$C2#$D2#$C1#$CE#$CF' '#$CE#$C1#$CA#$C2#$CC#$C9#$D6#$DE#$C9#$CA' '#$D2#$A6#$D7#$C5#$CE#$D8' '#$C4#$CF' '#$D0#$CF#$D4#$CF#$DE#$CE#$CF#$C7#$CF'', Wm.DeskDlg.Ctl[5].Sel = 2);
  Wm.DeskDlg.Ctl[5].Sel := 1;
  Wm.DeskDlg.Result := 1;
  WmDeskTake(Wm, Dmg);
  Check(#$D3#$D4#$A6#$CC': "'#$FA#$C1#$D3#$D4#$CF#$D3#$D5#$D7#$C1#$D4#$C9'" '#$D3#$D4#$C1#$D7#$C9#$D4#$D8' '#$D2#$A6#$D7#$C5#$CE#$D8' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2#$D5' '#$DA#$A6' '#$D3#$D0#$C9#$D3#$CB#$D5'', Wm.Zoom = 5);
  Wm.DeskApply := False;
  Check(#$D3#$D4#$A6#$CC': '#$D3#$D0#$C9#$D3#$CF#$CB' '#$DA#$CE#$C1#$DE#$CB#$A6#$D7' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$D0#$CF#$D4#$CF#$DE#$CE#$C9#$CA' '#$D3#$D4#$C9#$CC#$D8' ('#$D0#$CC#$CF#$D3#$CB#$A6')', Wm.DeskDlg.Ctl[7].Sel = 0);
  Wm.DeskDlg.Ctl[7].Sel := 1;
  Wm.DeskDlg.Result := 1;
  WmDeskTake(Wm, Dmg);
  Check(#$D3#$D4#$A6#$CC': "'#$FA#$C1#$D3#$D4#$CF#$D3#$D5#$D7#$C1#$D4#$C9'" '#$D7#$A6#$C4#$C4#$C1#$A4' '#$D7#$C9#$C2#$A6#$D2' '#$D3#$D4#$C9#$CC#$C0' '#$DA#$CE#$C1#$DE#$CB#$A6#$D7'', Wm.DeskApply and (Wm.DeskIconSel = 1));
  Wm.DeskApply := False;
  Check(#$DA#$CE#$C1#$DE#$CB#$C9': '#$D3#$D4#$C9#$CC#$D8' 1 '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1', 2 '#$A6' -1 '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$C0#$D4#$D8#$D3#$D1'',
        IconStyleApply(1) and (IconStyle = 1) and (not IconStyleApply(2)) and (not IconStyleApply(-1)) and (IconStyle = 1));
  Check(#$DA#$CE#$C1#$DE#$CB#$C9': '#$D5' '#$D3#$D4#$C9#$CC#$A6' '#$DA' '#$C4#$C9#$DA#$C5#$D2#$C9#$CE#$C7#$CF#$CD' '#$CD#$C1#$CC#$C0#$CE#$CF#$CB' '#$CE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$C4#$CC#$D1' '#$D7#$C9#$DB#$CE#$A6' '#$CA' '#$DA#$C5#$D2#$CE#$C1'',
        (IconInkCount(IconCherry) > 0) and (IconInkCount(IconSeed) > 0));
  IconStyleApply(0);
  Wm.DeskDlg.Ctl[9].Sel := 2;
  Wm.DeskDlg.Result := 3;
  WmDeskTake(Wm, Dmg);
  Check(#$D3#$D4#$A6#$CC': "'#$F0#$C5#$D2#$C5#$CA#$D4#$C9' '#$C4#$CF'" '#$D3#$D4#$C1#$D7#$C9#$D4#$D8' '#$F3#$CF#$CE#$C3#$C5' '#$D0#$CF#$D3#$C5#$D2#$C5#$C4#$C9#$CE#$A6' '#$CE#$C1' '#$D3#$D7#$CF#$A4#$CD#$D5' '#$D2#$A6#$D7#$CE#$A6'',
        (Wm.CamX = 0) and (Wm.CamY = Round(8.2 * PxPerKpc)) and (Wm.Zoom = GoZoom[2]));
  Wm.DeskDlg.Result := 4;
  WmDeskTake(Wm, Dmg);
  Check(#$D3#$D4#$A6#$CC': "'#$EE#$C1' '#$CD#$A6#$D3#$C3#$C5'" '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$D3#$D4#$A6#$CC'', (Wm.CamX = 0) and (Wm.CamY = 0) and (Wm.ViewX = 0) and (Wm.ViewY = 0));
  { зоря (ADR 0030) }
  Check(#$DA#$CF#$D2#$D1': '#$CE#$C1#$D0#$D2#$D1#$CD' '#$DA#$C1' '#$DA#$D3#$D5#$D7#$CF#$CD' ('#$C3#$C5#$CE#$D4#$D2', '#$D7#$A6#$D3#$D8', '#$C4#$A6#$C1#$C7#$CF#$CE#$C1#$CC#$D8', '#$CD#$C1#$CA#$D6#$C5' '#$D7#$A6#$D3#$D8')',
        (StarDirection(5, 5) = -1) and (StarDirection(30, 0) = 0) and (StarDirection(30, -30) = 1) and
        (StarDirection(0, -30) = -1) and (StarDirection(-30, -30) = 3) and (StarDirection(-30, 0) = 4) and
        (StarDirection(-30, 30) = 5) and (StarDirection(0, 30) = -1) and (StarDirection(30, 30) = 7) and
        (StarDirection(30, -5) = 0) and (StarDirection(-5, 30) = -1));
  Check(#$DA#$CF#$D2#$D1': '#$CB#$CF#$D2#$A6#$CE#$D8' '#$CD#$C1#$A4' 4 '#$D7#$D5#$D3#$C1' '#$D7' '#$D2#$A6#$DA#$CE#$C9#$C8' '#$CE#$C1#$D0#$D2#$D1#$CD#$CB#$C1#$C8', "'#$ED#$C1#$D3#$DB#$D4#$C1#$C2'" '#$D0#$D2#$C1#$D7#$CF#$D2#$D5#$DE' '#$D5#$C7#$CF#$D2#$A6'',
        (StarItemCount(stMenuRoot) = 4) and (StarFind(stMenuRoot, 1) = 0) and (StarFind(stMenuRoot, 2) = -1) and
        (StarItem(stMenuRoot, 0).Sub = stMenuZoom));
  Check(#$DA#$CF#$D2#$D1': '#$D0#$CF#$C4#$A6#$D1' "'#$D0#$D2#$C1#$D7#$C1' '#$CB#$CE#$CF#$D0#$CB#$C1'" '#$D0#$C9#$DB#$C5#$D4#$D8#$D3#$D1' '#$CA' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1' '#$D2#$D1#$C4#$CB#$CF#$CD' r',
        (EventToLine(MakeMouse(evMouseMenu, 0, 0)) = 'r') and
        (LineToEvent('r', 7, 9, EvS) = '') and (EvS.Kind = evMouseMenu) and (EvS.X = 7) and (EvS.Y = 9));
  Wm.Zoom := 10;
  WmStarOpen(Wm, Wm.ScreenW div 2, Wm.ScreenH div 2, Dmg);
  Check(#$DA#$CF#$D2#$D1': '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1' '#$D7' '#$C3#$C5#$CE#$D4#$D2#$A6', '#$D0#$D2#$CF#$CD#$A6#$CE#$D8' '#$CE#$C5' '#$D7#$C9#$C2#$D2#$C1#$CE#$CF'', Wm.StarOpen and (Wm.StarLevel = 0) and (Wm.StarSel[0] = -1));
  WmStarRelease(Wm, Dmg);
  Check(#$DA#$CF#$D2#$D1': '#$D7#$A6#$C4#$D0#$D5#$D3#$CB#$C1#$CE#$CE#$D1' '#$D7' '#$C3#$C5#$CE#$D4#$D2#$A6' '#$D3#$CB#$C1#$D3#$CF#$D7#$D5#$A4', '#$CD#$C1#$D3#$DB#$D4#$C1#$C2' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C9#$D7#$D3#$D1'', (not Wm.StarOpen) and (Wm.Zoom = 10));
  WmStarOpen(Wm, Wm.ScreenW div 2, Wm.ScreenH div 2, Dmg);
  SX := Wm.StarCX[0];
  SY := Wm.StarCY[0];
  WmStarMove(Wm, SX + StarTipDX[1], SY + StarTipDY[1], Dmg);
  Check(#$DA#$CF#$D2#$D1': '#$D0#$D2#$CF#$CD#$A6#$CE#$D8' "'#$ED#$C1#$D3#$DB#$D4#$C1#$C2'" '#$CE#$C1' '#$CB#$A6#$CE#$C3#$A6' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$D0#$A6#$C4#$DA#$CF#$D2#$C0' '#$DA' '#$C3#$C5#$CE#$D4#$D2#$CF#$CD' '#$CE#$C1' '#$CB#$A6#$CE#$C3#$A6' '#$D0#$D2#$CF#$CD#$C5#$CE#$D1'',
        (Wm.StarLevel = 1) and (Wm.StarMenu[1] = stMenuZoom) and (Wm.StarCX[1] = SX + StarTipDX[1]) and (Wm.StarCY[1] = SY + StarTipDY[1]));
  WmStarMove(Wm, Wm.StarCX[1] + StarTipDX[3], Wm.StarCY[1] + StarTipDY[3], Dmg);
  Check(#$DA#$CF#$D2#$D1': '#$D5' '#$D0#$A6#$C4#$DA#$CF#$D2#$A6' '#$CC#$A6#$D7#$CF#$D2#$D5#$DE' '#$D7#$C9#$C2#$D2#$C1#$CE#$CF' "'#$FA#$C2#$CC#$C9#$DA#$D8#$CB#$C1'"', Wm.StarSel[1] = 0);
  WmStarRelease(Wm, Dmg);
  Check(#$DA#$CF#$D2#$D1': '#$D7#$A6#$C4#$D0#$D5#$D3#$CB#$C1#$CE#$CE#$D1' '#$CE#$C1' '#$CC#$C9#$D3#$D4#$CB#$D5' '#$D3#$D4#$C1#$D7#$C9#$D4#$D8' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2' 0', (not Wm.StarOpen) and (Wm.Zoom = 0));
  WmStarOpen(Wm, Wm.ScreenW div 2, Wm.ScreenH div 2, Dmg);
  WmStarMove(Wm, Wm.StarCX[0] + StarTipDX[7], Wm.StarCY[0] + StarTipDY[7], Dmg);
  WmStarRelease(Wm, Dmg);
  Check(#$DA#$CF#$D2#$D1': "'#$EE#$C1' '#$CD#$A6#$D3#$C3#$C5'" '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$C4#$CF#$CD#$C1#$DB#$CE#$A6#$CA' '#$D2#$A6#$D7#$C5#$CE#$D8'', (not Wm.StarOpen) and (Wm.Zoom = ZoomHome));
  WmStarOpen(Wm, Wm.ScreenW div 2, Wm.ScreenH div 2, Dmg);
  WmStarMove(Wm, Wm.StarCX[0] - StarEyeDX, Wm.StarCY[0] + StarEyeDY, Dmg);
  Check(#$D7#$D5#$D3#$C1': '#$CC#$A6#$D7#$C5' '#$CF#$CB#$CF' '#$D0#$A6#$C4' '#$D7#$CB#$C1#$DA#$A6#$D7#$CE#$C9#$CB#$CF#$CD', '#$D6#$CF#$C4#$C5#$CE' '#$D7#$D5#$D3' '#$CE#$C5' '#$D7#$C9#$C2#$D2#$C1#$CE#$C9#$CA'',
        (Wm.StarEyeOn = seLeft) and (Wm.StarSel[0] = -1));
  N := Wm.Count;
  WmStarRelease(Wm, Dmg);
  Check(#$D7#$D5#$D3#$C1': '#$D0#$D2#$C9#$D3#$D7#$D1#$D4#$C1' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$CF#$CB#$D2#$C5#$CD#$C5' '#$D7#$A6#$CB#$CE#$CF' '#$DA' '#$D4#$CF#$DE#$CE#$C9#$CD' '#$D4#$C5#$CB#$D3#$D4#$CF#$CD'',
    (Wm.DedicationId <> 0) and (Wm.Count = N + 1) and
    (Wm.Win[Wm.Count - 1].Title = #$F0#$D2#$C9#$D3#$D7#$D1#$D4#$C1' '#$FB#$CF#$CB#$CF#$CC#$C1#$C4#$C3#$A6'') and
    (Wm.DedicationDlg.Count = 4) and
    (Wm.DedicationDlg.Ctl[0].Text = #$F0#$D2#$C9#$D3#$D7#$D1#$DE#$D5#$A4#$D4#$D8#$D3#$D1' '#$CD#$CF#$A7#$CA'') and
    (Wm.DedicationDlg.Ctl[1].Text = #$D5#$CC#$C0#$C2#$CC#$C5#$CE#$A6#$CA' '#$CB#$A6#$DB#$C3#$A6'') and
    (Wm.DedicationDlg.Ctl[2].Text = #$FB#$CF#$CB#$CF#$CC#$C1#$C4#$C3#$A6'.'));
  Wm.DedicationDlg.Result := 1;
  WmDedicationTake(Wm, Dmg);
  Check(#$D7#$D5#$D3#$C1': "'#$E7#$C1#$D2#$C1#$DA#$C4'" '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$D7#$A6#$CB#$CE#$CF' '#$CA' '#$CF#$DE#$C9#$DD#$C1#$A4' '#$CA#$CF#$C7#$CF' Id',
    (Wm.DedicationId = 0) and (Wm.Count = N));
  WmStarOpen(Wm, Wm.ScreenW div 2, Wm.ScreenH div 2, Dmg);
  WmStarMove(Wm, Wm.StarCX[0] + StarEyeDX, Wm.StarCY[0] + StarEyeDY, Dmg);
  WmStarRelease(Wm, Dmg);
  Check(#$D7#$D5#$D3#$C1': '#$D0#$D2#$C1#$D7#$C5' '#$CF#$CB#$CF' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' "'#$EB#$A6#$D4' '#$CB#$C1#$D6#$C5'"',
    (Wm.WishId <> 0) and (Wm.Count = N + 1) and (Wm.Win[Wm.Count - 1].Title = #$EB#$A6#$D4' '#$CB#$C1#$D6#$C5''));
  Wm.WishDlg.Result := 1;
  WmWishTake(Wm, Dmg);
  Check(#$D7#$D5#$D3#$C1': "'#$ED#$D5#$D2'" '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$D7#$A6#$CB#$CE#$CF'', (Wm.WishId = 0) and (Wm.Count = N));
  { налаштування: ключ╕ файла }
  PrefsCollect(P);
  Check(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1': '#$CB#$CC#$C0#$DE#$A6' '#$C6#$CF#$CE#$D5' '#$CA' '#$DA#$C5#$D2#$CE#$C1' '#$DA#$C1#$D0#$C9#$D3#$D5#$C0#$D4#$D8#$D3#$D1' '#$CA' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$C0#$D4#$D8#$D3#$D1' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9'',
        (SettingsParse('desk.background=1' + LineEnding + 'desk.negative=1' + LineEnding + 'seed.value=42', P) = '') and
        (P.DeskBg = 1) and (P.DeskNeg = 1) and (P.Seed = 42) and
        (SettingsParse('desk.background=7', P) <> '') and (SettingsParse('desk.negative=2', P) <> '') and
        (SettingsParse('seed.value=-3', P) <> ''));
  SeedApply(Seed0);
  BgApply(1, False);
end;

{ Л╕чильник часу кадру й стор╕нка "Кадр". }
procedure FrameTimeSelfTest;
var
  Wm: TWm;
  Dmg: TRegion;
  I: LongInt;
  T0, T1: Int64;
begin
  FtReset;
  Check(#$CB#$C1#$C4#$D2': '#$D0#$A6#$D3#$CC#$D1' '#$D3#$CB#$C9#$C4#$C1#$CE#$CE#$D1' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5#$CD#$C1'', (FtCount = 0) and (FtTotal = 0) and (FtAvg = 0) and (FtMax = 0) and (FtOver = 0));
  FtRecord(1000); FtRecord(3000); FtRecord(20000);
  Check(#$CB#$C1#$C4#$D2': '#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA', '#$D3#$C5#$D2#$C5#$C4#$CE#$A6#$CA', '#$CE#$C1#$CA#$C7#$A6#$D2#$DB#$C9#$CA', '#$D0#$CF#$CE#$C1#$C4' '#$C2#$C0#$C4#$D6#$C5#$D4'',
        (FtLast = 20000) and (FtAvg = 8000) and (FtMax = 20000) and (FtOver = 1) and (FtCount = 3) and (FtTotal = 3));
  FtReset;
  for I := 1 to FtRing + 10 do
    FtRecord(100);
  FtRecord(5000);
  Check(#$CB#$C1#$C4#$D2': '#$D0#$C1#$CD''''#$D1#$D4#$C1#$A4#$CD#$CF' '#$CC#$C9#$DB#$C5' '#$CF#$D3#$D4#$C1#$CE#$CE#$A6' FtRing '#$CB#$C1#$C4#$D2#$A6#$D7', '#$C1' '#$D7#$D3#$D8#$CF#$C7#$CF' '#$D2#$C1#$C8#$D5#$A4#$CD#$CF' '#$D7#$D3#$A6'',
        (FtCount = FtRing) and (FtTotal = FtRing + 11) and (FtMax = 5000) and (FtLast = 5000));
  FtRecord(-7);
  Check(#$CB#$C1#$C4#$D2': '#$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CA' '#$DE#$C1#$D3' ('#$DA#$C2#$A6#$CA' '#$C7#$CF#$C4#$C9#$CE#$CE#$C9#$CB#$C1') '#$D2#$C1#$C8#$D5#$A4#$D4#$D8#$D3#$D1' '#$CE#$D5#$CC#$C5#$CD'', FtLast = 0);
  T0 := FtNowUs; T1 := FtNowUs;
  Check(#$CB#$C1#$C4#$D2': '#$C7#$CF#$C4#$C9#$CE#$CE#$C9#$CB' '#$CE#$C5' '#$CA#$C4#$C5' '#$CE#$C1#$DA#$C1#$C4'', T1 >= T0);
  Check(#$CB#$C1#$C4#$D2': '#$CD#$A6#$CB#$D2#$CF#$D3#$C5#$CB#$D5#$CE#$C4#$C9' '#$D1#$CB' "2,3 '#$CD#$D3'"', (FtMs(2345) = '2,3 '#$CD#$D3'') and (FtMs(0) = '0,0 '#$CD#$D3'') and (FtMs(16667) = '16,7 '#$CD#$D3''));
  FtReset;
  FtRecord(2345);
  WmInit(Wm, 480, 270);
  SetLength(Dmg, 0);
  WmFrameOpen(Wm, Dmg);
  Check(#$CB#$C1#$C4#$D2': '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1', '#$D5' '#$D3#$D0#$C9#$D3#$CB#$D5' '#$DB#$A6#$D3#$D4#$D8' '#$D2#$D1#$C4#$CB#$A6#$D7'', (Wm.FrmId <> 0) and (Wm.FrmDlg.Ctl[1].ItemCount = 6));
  Wm.FrmDlg.Result := 3;
  WmFrameTake(Wm, Dmg);
  Check(#$CB#$C1#$C4#$D2': "'#$F3#$CB#$C9#$CE#$D5#$D4#$C9'" '#$CF#$C2#$CE#$D5#$CC#$D1#$A4' '#$CC#$A6#$DE#$C9#$CC#$D8#$CE#$C9#$CB' '#$CA' '#$CF#$CE#$CF#$D7#$CC#$C0#$A4' '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$D5'', (FtTotal = 0) and (Wm.FrmId <> 0));
  Wm.FrmDlg.Result := 2;
  WmFrameTake(Wm, Dmg);
  Check(#$CB#$C1#$C4#$D2': "'#$FA#$C1#$CB#$D2#$C9#$D4#$C9'" '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$D5'', Wm.FrmId = 0);
  FtReset;
end;

{ ╤конки програм на стол╕ (ADR 0024): малюнок, розкладка, виб╕р, подв╕йний кл╕к, зсув з╕ столом. }
var
  IconDlg: TDialog;           { не в стеку: запис великий }

{ Текст одн╕╓╖ служби так, як ╖╖ в╕дда╓ Shepherd 1.0.9 (поля з service->sexp). }
function SampleService(const Name, Status: string; OneShot, Failing: Boolean): string;
var
  Fl, Os: string;
begin
  if Failing then Fl := '(1234.5 5678.25)' else Fl := '()';
  if OneShot then Os := '#t' else Os := '#f';
  Result := '(service (version 0) (provides (' + Name + ')) (requires (user-processes udev)) (respawn? #f) ' +
    '(docstring "'#$F3#$CC#$D5#$D6#$C2#$C1' \"' + Name + '\".") (enabled? #t) (running ' + Status + ') (conflicts ()) ' +
    '(last-respawns ()) (status-changes ((running . 1234.5))) (startup-failures ' + Fl + ') (status ' + Status + ') ' +
    '(one-shot? ' + Os + ') (transient? #f) (respawn-limit (5 . 7)) (respawn-delay 0.1) (actions (stop)) ' +
    '(exit-statuses ()) (recent-messages ("'#$D0#$C5#$D2#$DB#$C5'" "'#$CF#$D3#$D4#$C1#$CE#$CE#$A4' '#$D0#$CF#$D7#$A6#$C4#$CF#$CD#$CC#$C5#$CE#$CE#$D1'")) (log-files ("/var/log/x.log")) ' +
    '(pending-replacement? #f))';
end;

function SampleReply(const Services: string): string;
begin
  Result := '(reply (version 0) (result ((' + Services + '))) (error #f) (messages ()))';
end;

procedure ServicesSelfTest;
var
  Wm: TWm;
  Dmg: TRegion;
  SL: TShList;
  T: TSxTree;
  Rep, Err, All: string;
  I, N: LongInt;
begin
  Check('Shepherd: '#$C4#$D5#$D6#$CB#$C9' '#$DA#$C2#$C1#$CC#$C1#$CE#$D3#$CF#$D7#$C1#$CE#$A6' '#$CC#$C9#$DB#$C5' '#$D7' '#$DA#$C1#$D7#$C5#$D2#$DB#$C5#$CE#$CF#$CD#$D5' '#$D7#$C9#$D2#$C1#$DA#$A6'',
        SxBalanced('(a (b "c)") d)') and (not SxBalanced('(a (b)')) and (not SxBalanced('"abc')) and
        (not SxBalanced('   ')) and SxBalanced('(a) (b)'));
  Check('Shepherd: '#$D2#$CF#$DA#$C2#$A6#$D2' '#$D7#$C9#$D2#$C1#$DA#$D5' '#$DA' '#$D2#$D1#$C4#$CB#$C1#$CD#$C9', '#$C5#$CB#$D2#$C1#$CE#$D5#$D7#$C1#$CE#$CE#$D1#$CD' '#$A6' '#$CB#$D2#$C1#$D0#$CB#$CF#$D7#$CF#$C0' '#$D0#$C1#$D2#$CF#$C0'',
        (SxParse('(a "b \" c" (d . 5) #t)', T) = '') and (SxChild(T, 0) >= 0) and
        (T.N[SxNextOf(T, SxChild(T, SxChild(T, 0)))].Text = 'b " c'));
  Check('Shepherd: '#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$C9#$CA', '#$DA#$C1#$CA#$D7#$C1' '#$C4#$D5#$D6#$CB#$C1', '#$CE#$C5#$D0#$C1#$D2#$CE#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$A6' '#$D0#$CF#$D2#$CF#$D6#$CE#$A4' '#$C3#$C5' '#$D0#$CF#$CD#$C9#$CC#$CB#$C9'',
        (SxParse('(a (b)', T) <> '') and (SxParse('(a))', T) <> '') and (SxParse('(a "b)', T) <> '') and
        (SxParse('   ', T) <> ''));
  All := '';
  for I := 1 to SxMaxDepth + 3 do All := All + '(';
  Check('Shepherd: '#$CE#$C1#$C4#$D4#$CF' '#$C7#$CC#$C9#$C2#$CF#$CB#$C1' '#$D7#$CB#$CC#$C1#$C4#$C5#$CE#$A6#$D3#$D4#$D8' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', SxParse(All, T) <> '');
  Check('Shepherd: '#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$CC#$C9#$DB#$C5' "status" '#$CE#$C1#$C4' '#$D3#$CC#$D5#$D6#$C2#$CF#$C0' root, '#$D7#$C9#$D2#$C1#$DA' '#$DA#$C1#$D7#$C5#$D2#$DB#$C5#$CE#$C9#$CA'',
        (Pos('(shepherd-command (version 0) (action status) (service root)', ShStatusCommand) = 1) and
        SxBalanced(ShStatusCommand) and (Pos('start', ShStatusCommand) = 0) and
        (Pos('stop', ShStatusCommand) = 0) and (Pos('eval', ShStatusCommand) = 0));
  Rep := SampleReply(SampleService('vyshnia', 'running', False, False) + ' ' +
    SampleService('udev', 'running', False, False) + ' ' +
    SampleService('mcron', 'stopped', False, True) + ' ' +
    SampleService('networking', 'starting', False, False) + ' ' +
    SampleService('file-systems', 'stopped', True, False));
  Err := ShParseStatus(Rep, SL);
  Check('Shepherd: '#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$D8' '#$D2#$CF#$DA#$A6#$C2#$D2#$C1#$CE#$CF', '#$D0''''#$D1#$D4#$D8' '#$D3#$CC#$D5#$D6#$C2'', (Err = '') and (SL.Count = 5) and (SL.Total = 5));
  ShSort(SL);
  Check('Shepherd: '#$D0#$CF#$D2#$D1#$C4#$CF#$CB': '#$DA#$C2#$A6#$CA', '#$D0#$D2#$CF#$CD#$A6#$D6#$CE#$C9#$CA' '#$D3#$D4#$C1#$CE', '#$D7#$C9#$CB#$CF#$CE#$C1#$CE#$C1', '#$D0#$D2#$C1#$C3#$C0#$C0#$DE#$A6' '#$DA#$C1' '#$CE#$C1#$DA#$D7#$CF#$C0'',
        (SL.Item[0].Name = 'mcron') and (SL.Item[1].Name = 'networking') and (SL.Item[2].Name = 'file-systems') and
        (SL.Item[3].Name = 'udev') and (SL.Item[4].Name = 'vyshnia'));
  Check('Shepherd: '#$D0#$CF#$CC#$D1' '#$D3#$CC#$D5#$D6#$C2#$C9': '#$DA#$C2#$CF#$A7', '#$D7#$C9#$CB#$CF#$CE#$C1#$CE#$C1', '#$D0#$CF#$D7#$A6#$C4#$CF#$CD#$CC#$C5#$CE#$CE#$D1'',
        (SL.Item[0].Failures = 2) and SL.Item[2].OneShot and (SL.Item[0].Msg = #$CF#$D3#$D4#$C1#$CE#$CE#$A4' '#$D0#$CF#$D7#$A6#$C4#$CF#$CD#$CC#$C5#$CE#$CE#$D1''));
  Check('Shepherd: '#$D2#$D1#$C4#$CF#$CB' '#$D3#$D0#$C9#$D3#$CB#$D5' '#$DA' '#$D0#$CF#$DA#$CE#$C1#$DE#$CB#$CF#$C0' '#$CA' '#$CE#$C1#$DA#$D7#$CF#$C0' '#$D3#$D4#$C1#$CE#$D5'',
        (ShLine(SL.Item[0]) = '! mcron: '#$DA#$C2#$A6#$CA'') and (ShLine(SL.Item[1]) = '^ networking: '#$D3#$D4#$C1#$D2#$D4#$D5#$A4'') and
        (ShLine(SL.Item[2]) = '- file-systems: '#$D7#$C9#$CB#$CF#$CE#$C1#$CE#$C1'') and (ShLine(SL.Item[4]) = '+ vyshnia: '#$D0#$D2#$C1#$C3#$C0#$A4''));
  Check('Shepherd: '#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$D8' '#$C2#$C5#$DA' '#$D7#$CB#$CC#$C1#$C4#$C5#$CE#$CF#$C7#$CF' '#$D0#$C5#$D2#$C5#$CC#$A6#$CB#$D5' '#$D4#$C5#$D6' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1'',
        (ShParseStatus('(reply (version 0) (result (' + SampleService('a', 'running', False, False) +
          ')) (error #f) (messages ()))', SL) = '') and (SL.Total = 1));
  Check('Shepherd: '#$D0#$CF#$CD#$C9#$CC#$CB#$C1' '#$D7#$A6#$C4' '#$C4#$C5#$CD#$CF#$CE#$C1', '#$DE#$D5#$D6#$C9#$CA' '#$D7#$C9#$D2#$C1#$DA' '#$A6' '#$CF#$C2#$D2#$C9#$D7' '#$CE#$C5' '#$D3#$D4#$C1#$C0#$D4#$D8' '#$D0#$C5#$D2#$C5#$CC#$A6#$CB#$CF#$CD'',
        (ShParseStatus('(reply (version 0) (result #f) (error (error (version 0) service-not-found root)) (messages ()))', SL) <> '') and
        (ShParseStatus('(hello world)', SL) <> '') and (ShParseStatus('(reply (version 0) (result ((', SL) <> '') and
        (ShParseStatus('(reply (version 0) (result (())) (error #f) (messages ()))', SL) <> ''));
  { багато служб: показу╓мо не б╕льше п'ятнадцяти й кажемо про решту }
  All := '';
  for I := 1 to 20 do
    All := All + SampleService('svc' + IntToStr(100 + I), 'running', False, False) + ' ';
  Check('Shepherd: '#$C4#$D7#$C1#$C4#$C3#$D1#$D4#$D8' '#$D3#$CC#$D5#$D6#$C2' '#$DE#$C9#$D4#$C1#$C0#$D4#$D8#$D3#$D1' '#$C2#$C5#$DA' '#$D7#$D4#$D2#$C1#$D4'', (ShParseStatus(SampleReply(All), SL) = '') and (SL.Total = 20) and (SL.Count = 20));
  Check('Shepherd: '#$C4#$CF#$D7#$C7#$C1' '#$CE#$C1#$DA#$D7#$C1' '#$D3#$CC#$D5#$D6#$C2#$C9' '#$CE#$C5' '#$CF#$C2#$D2#$A6#$DA#$C1#$A4#$D4#$D8#$D3#$D1' '#$C4#$CF' '#$C4#$D7#$CF#$DA#$CE#$C1#$DE#$CE#$CF#$D3#$D4#$A6'',
        ShLine(SL.Item[0]) = '+ svc101: '#$D0#$D2#$C1#$C3#$C0#$A4'');
  SL.Item[0].Name := 'console-font-tty4';
  Check('Shepherd: '#$CE#$C1#$DA#$D7#$C1' '#$A6#$DA' '#$C3#$C9#$C6#$D2#$CF#$C0' '#$CE#$C1#$D0#$D2#$C9#$CB#$A6#$CE#$C3#$A6' '#$D7#$C9#$C4#$CE#$C1' '#$D0#$CF#$D7#$CE#$A6#$D3#$D4#$C0' '#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$D7#$CD#$A6#$DD#$D5#$A4#$D4#$D8#$D3#$D1' '#$D7' '#$C5#$CC#$C5#$CD#$C5#$CE#$D4' '#$D3#$D0#$C9#$D3#$CB#$D5'',
        (ShLine(SL.Item[0]) = '+ console-font-tty4: '#$D0#$D2#$C1#$C3#$C0#$A4'') and (Length(ShLine(SL.Item[0])) < 47));
  SL.Item[0].Name := 'svc101';
  WmInit(Wm, 480, 270);
  SetLength(Dmg, 0);
  WmServicesShow(Wm, SL, '', Dmg);
  Check(#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' "'#$F3#$CC#$D5#$D6#$C2#$C9'": '#$D0''''#$D1#$D4#$CE#$C1#$C4#$C3#$D1#$D4#$D8' '#$D3#$CC#$D5#$D6#$C2' '#$A6' '#$D2#$D1#$C4#$CF#$CB' '#$D0#$D2#$CF' '#$D2#$C5#$DB#$D4#$D5'',
        (Wm.SvcId <> 0) and (Wm.SvcDlg.Ctl[1].ItemCount = 16) and (Pos(#$DD#$C5' 5', string(Wm.SvcDlg.Ctl[1].Items[15])) > 0));
  Wm.SvcDlg.Result := 2;
  WmServicesTake(Wm, Dmg);
  Check(#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' "'#$F3#$CC#$D5#$D6#$C2#$C9'": "'#$FA#$C1#$CB#$D2#$C9#$D4#$C9'" '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$D7#$A6#$CB#$CE#$CF'', Wm.SvcId = 0);
  ShParseStatus(Rep, SL);
  ShSort(SL);
  WmServicesShow(Wm, SL, '', Dmg);
  N := Wm.Count;
  Check(#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' "'#$F3#$CC#$D5#$D6#$C2#$C9'": '#$D0''''#$D1#$D4#$D8' '#$D2#$D1#$C4#$CB#$A6#$D7', '#$D0#$C5#$D2#$DB#$C9#$CA' '#$C3#$C5' '#$DA#$C2#$A6#$CA'',
        (Wm.SvcDlg.Ctl[1].ItemCount = 5) and (Pos('! mcron', string(Wm.SvcDlg.Ctl[1].Items[0])) = 1));
  WmServicesShow(Wm, SL, '', Dmg);
  Check(#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' "'#$F3#$CC#$D5#$D6#$C2#$C9'": '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1' '#$D0#$A6#$C4#$CE#$A6#$CD#$C1#$A4' '#$CE#$C1#$D1#$D7#$CE#$C5' '#$D7#$A6#$CB#$CE#$CF'', Wm.Count = N);
  Wm.SvcSocket := '/nonexistent/vyshnia-test-socket';
  Wm.SvcDlg.Result := 1;
  WmServicesTake(Wm, Dmg);
  Check(#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' "'#$F3#$CC#$D5#$D6#$C2#$C9'": "'#$EF#$CE#$CF#$D7#$C9#$D4#$C9'" '#$C2#$C5#$DA' Shepherd '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$D0#$CF#$CD#$C9#$CC#$CB#$D5', '#$C1' '#$CE#$C5' '#$DA#$C1#$D7#$C9#$D3#$C1#$A4'',
        (Wm.SvcId <> 0) and (Wm.SvcDlg.Ctl[1].ItemCount = 1) and (Pos(#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA'', string(Wm.SvcDlg.Ctl[1].Items[0])) > 0));
  Wm.SvcDlg.Result := 2;
  WmServicesTake(Wm, Dmg);
  Check('Shepherd: '#$D7#$C9#$CB#$CC#$C9#$CB' '#$CE#$C5#$A6#$D3#$CE#$D5#$C0#$DE#$CF#$C7#$CF' '#$D3#$CF#$CB#$C5#$D4#$C1' '#$C4#$C1#$A4' '#$D0#$CF#$CD#$C9#$CC#$CB#$D5'', ShQuery('/nonexistent/vyshnia-test-socket', ShStatusCommand, Rep) <> '');
  { стор╕нка в списку налаштувань }
  SetLength(Dmg, 0);
  WmSettingsOpen(Wm, Dmg);
  Check(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1': '#$C4#$C5#$D7''''#$D1#$D4#$C9#$CA' '#$D0#$D5#$CE#$CB#$D4' "'#$F3#$CC#$D5#$D6#$C2#$C9'"',
        (Wm.SetDlg.Ctl[1].ItemCount = 12) and (Wm.SetDlg.Ctl[1].Items[8] = #$F3#$CC#$D5#$D6#$C2#$C9''));
  Wm.SetDlg.Ctl[1].Sel := 8;
  Wm.SetDlg.Result := 1;
  WmSettingsTake(Wm, Dmg);
  Check(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1': "'#$F3#$CC#$D5#$D6#$C2#$C9'" '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$D5' '#$D3#$CC#$D5#$D6#$C2'', Wm.SvcId <> 0);
end;

procedure WriteTestFile(const P: string; N: LongInt);
var
  F: file;
  B: array[0..63] of Byte;
begin
  FillChar(B, SizeOf(B), 65);
  AssignFile(F, P);
  Rewrite(F, 1);
  BlockWrite(F, B, N);
  CloseFile(F);
end;

procedure RealFsSelfTest;
var
  Root: string;
  Fs: TRealFs;
  E: TEntryArray;
  Cm: TCommander;
  Cnt0, Cnt1: LongInt;
  OkList, HasA, HasSub: Boolean;
  I, K: LongInt;
  LnkOk: Boolean;
begin
  Root := IncludeTrailingPathDelimiter(GetTempDir) + 'vy-realfs-test';
  ForceDirectories(Root + '/sub');
  ForceDirectories(Root + '/empty');
  WriteTestFile(Root + '/a.txt', 5);
  WriteTestFile(Root + '/sub/b.txt', 7);
  Fs := TRealFs.Create(Root);
  Cm := TCommander.Create(Fs);
  try
    OkList := Fs.List('/', E);
    HasA := False;
    HasSub := False;
    for I := 0 to High(E) do
    begin
      if (E[I].Name = 'a.txt') and (not E[I].IsDir) and (E[I].Size = 5) then HasA := True;
      if (E[I].Name = 'sub') and E[I].IsDir then HasSub := True;
    end;
    Check(#$D3#$D0#$D2#$C1#$D7#$D6#$CE#$D1' '#$E6#$F3': '#$CB#$CF#$D2#$A6#$CE#$D8' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$C6#$C1#$CA#$CC' '#$A6#$DA' '#$D2#$CF#$DA#$CD#$A6#$D2#$CF#$CD' '#$A6' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7'', OkList and HasA and HasSub and (Length(E) = 3));
    Check(#$D3#$D0#$D2#$C1#$D7#$D6#$CE#$D1' '#$E6#$F3': '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7' '#$C4#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D0#$C5#$D2#$C5#$CC#$A6#$CB', '#$C1' '#$CE#$C5' '#$D0#$CF#$CD#$C9#$CC#$CB#$D5'',
          Fs.List('/empty', E) and (Length(E) = 0));
    Check(#$D3#$D0#$D2#$C1#$D7#$D6#$CE#$D1' '#$E6#$F3': '#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$CA' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7' '#$A6' '#$DB#$CC#$D1#$C8' '#$A6#$DA' ".." '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$C0#$D4#$D8#$D3#$D1'',
          (not Fs.List('/'#$CE#$C5#$CD#$C1'', E)) and (not Fs.List('/sub/../..', E)) and (not Fs.Exists('/../x')));
    Check(#$D3#$D0#$D2#$C1#$D7#$D6#$CE#$D1' '#$E6#$F3': Exists '#$A6' IsDir '#$D2#$CF#$DA#$D2#$A6#$DA#$CE#$D1#$C0#$D4#$D8' '#$C6#$C1#$CA#$CC' '#$A6' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7'',
          Fs.Exists('/a.txt') and (not Fs.IsDir('/a.txt')) and Fs.IsDir('/sub') and (not Fs.Exists('/'#$CE#$C5#$CD#$C1'')));
    Check(#$D3#$D0#$D2#$C1#$D7#$D6#$CE#$D1' '#$E6#$F3': '#$D3#$C9#$D3#$D4#$C5#$CD#$C1' '#$CC#$C9#$DB#$C5' '#$C4#$CC#$D1' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1'', Fs.ReadOnly);
    Check(#$D3#$D0#$D2#$C1#$D7#$D6#$CE#$D1' '#$E6#$F3': '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CE#$D1', '#$CB#$CF#$D0#$A6#$C0#$D7#$C1#$CE#$CE#$D1', '#$D0#$C5#$D2#$C5#$CD#$A6#$DD#$C5#$CE#$CE#$D1' '#$CA' '#$D7#$C9#$C4#$C1#$CC#$C5#$CE#$CE#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7#$CC#$D1#$C0#$D4#$D8'',
          (not Fs.MakeDir('/'#$CE#$CF#$D7#$C1'')) and (not Fs.Copy('/a.txt', '/c.txt')) and
          (not Fs.Move('/a.txt', '/d.txt')) and (not Fs.Remove('/a.txt')));
    Check(#$D3#$D0#$D2#$C1#$D7#$D6#$CE#$D1' '#$E6#$F3': '#$D0#$A6#$D3#$CC#$D1' '#$D3#$D0#$D2#$CF#$C2' '#$CE#$C1' '#$C4#$C9#$D3#$CB#$D5' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C9#$CC#$CF#$D3#$D8'',
          FileExists(Root + '/a.txt') and (not FileExists(Root + '/c.txt')) and
          (not FileExists(Root + '/d.txt')) and (not DirectoryExists(Root + '/'#$CE#$CF#$D7#$C1'')));
    { Командер над нею }
    Check(#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2' '#$CE#$C1' '#$D3#$D0#$D2#$C1#$D7#$D6#$CE#$A6#$CA' '#$E6#$F3': '#$D0#$C1#$CE#$C5#$CC#$D8' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$D7#$CD#$A6#$D3#$D4', '#$CB#$C1#$D4#$C1#$CC#$CF#$C7' '#$D0#$C5#$D2#$DB#$C9#$CD'',
          (Cm.Panel[0].Count = 3) and Cm.Panel[0].E[0].IsDir);
    Cnt0 := Cm.Panel[0].Count;
    Cm.Panel[0].Cursor := 1;
    Cm.Panel[0].Marked[1] := True;
    Cm.SwitchPanel;
    Cm.GoTo_(1, '/sub');
    Cm.SwitchPanel;
    Check(#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2' '#$CE#$C1' '#$D3#$D0#$D2#$C1#$D7#$D6#$CE#$A6#$CA' '#$E6#$F3': '#$CB#$CF#$D0#$A6#$C0#$D7#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$D0#$D2#$CF#$D0#$CF#$CE#$D5#$A4#$D4#$D8#$D3#$D1'',
          (not Cm.RequestCopy) and (Cm.Pend.Kind = opNone));
    Check(#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2' '#$CE#$C1' '#$D3#$D0#$D2#$C1#$D7#$D6#$CE#$A6#$CA' '#$E6#$F3': '#$D0#$C5#$D2#$C5#$CD#$A6#$DD#$C5#$CE#$CE#$D1', '#$D7#$C9#$C4#$C1#$CC#$C5#$CE#$CE#$D1' '#$CA' '#$CE#$CF#$D7#$C1' '#$D4#$C5#$CB#$C1' '#$CE#$C5' '#$D0#$D2#$CF#$D0#$CF#$CE#$D5#$C0#$D4#$D8#$D3#$D1'',
          (not Cm.RequestMove) and (not Cm.RequestDelete) and (not Cm.RequestMkDir(#$CE#$CF#$D7#$C1'')) and
          (Cm.Pend.Kind = opNone));
    Cm.Pend.Kind := opDelete;
    Cm.Pend.N := 1;
    Cm.Pend.Src[0] := '/a.txt';
    Cm.Confirm;
    Check(#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2' '#$CE#$C1' '#$D3#$D0#$D2#$C1#$D7#$D6#$CE#$A6#$CA' '#$E6#$F3': '#$CE#$C1#$D7#$A6#$D4#$D8' '#$D0#$D2#$C9#$CD#$D5#$D3#$CF#$D7#$C5' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D7#$C9#$CB#$CF#$CE#$D5#$A4'',
          FileExists(Root + '/a.txt') and (Cm.Pend.Kind = opNone) and (Cm.LastDone = 0));
    Check(#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2' '#$CE#$C1' '#$D3#$D0#$D2#$C1#$D7#$D6#$CE#$A6#$CA' '#$E6#$F3': '#$CB#$C1#$D4#$C1#$CC#$CF#$C7' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$D3#$D7#$A6#$CA' '#$D7#$CD#$A6#$D3#$D4' '#$DA' ".." '#$A6' '#$C2#$C5#$DA' '#$D3#$C1#$CD#$CF#$C7#$CF' '#$D3#$C5#$C2#$C5'',
          (Cm.Panel[1].Path = '/sub') and (Cm.Panel[1].Count = 2));
    Cnt1 := Cm.Panel[1].Count;
    Check(#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2' '#$CE#$C1' '#$D3#$D0#$D2#$C1#$D7#$D6#$CE#$A6#$CA' '#$E6#$F3': '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C9#$D7' '#$CB#$A6#$CC#$D8#$CB#$CF#$D3#$D4#$A6' '#$DA#$C1#$D0#$C9#$D3#$A6#$D7'', (Cnt0 = 3) and (Cnt1 = 2));
    { каталог з понад EntryMax записами }
    ForceDirectories(Root + '/many');
    for I := 1 to EntryMax + 20 do
      WriteTestFile(Root + '/many/f' + IntToStr(1000 + I) + '.txt', 1);
    Check(#$D3#$D0#$D2#$C1#$D7#$D6#$CE#$D1' '#$E6#$F3': '#$D7#$C5#$CC#$C9#$CB#$C9#$CA' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7' '#$D7#$A6#$C4#$C4#$C1#$A4' EntryMax '#$DA#$C1#$D0#$C9#$D3#$A6#$D7' '#$A6' '#$CF#$DA#$CE#$C1#$CB#$D5' "'#$A4' '#$DD#$C5'"',
          Fs.List('/many', E) and (Length(E) = EntryMax) and Fs.Truncated);
    Check(#$D3#$D0#$D2#$C1#$D7#$D6#$CE#$D1' '#$E6#$F3': '#$CE#$C1#$D3#$D4#$D5#$D0#$CE#$C9#$CA' '#$CE#$C5#$D7#$C5#$CC#$C9#$CB#$C9#$CA' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7' '#$D3#$CB#$C9#$C4#$C1#$A4' '#$CF#$DA#$CE#$C1#$CB#$D5'', Fs.List('/sub', E) and (not Fs.Truncated));
    Cm.GoTo_(0, '/many');
    Check(#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$D0#$C1#$CE#$C5#$CC#$D8' '#$D7#$C5#$CC#$C9#$CB#$CF#$C7#$CF' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7#$D5' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$CD#$C5#$D6#$D5' '#$CA' '#$D0#$CF#$DA#$CE#$C1#$DE#$C1#$A4', '#$DD#$CF' '#$A4' '#$DD#$C5'',
          (Cm.Panel[0].Count = EntryMax) and Cm.Panel[0].More);
    Cm.GoTo_(0, '/sub');
    Check(#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$D0#$C1#$CE#$C5#$CC#$D8' '#$CE#$C5#$D7#$C5#$CC#$C9#$CB#$CF#$C7#$CF' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7#$D5' '#$C2#$C5#$DA' "'#$A4' '#$DD#$C5'"', not Cm.Panel[0].More);
{$IFDEF UNIX}
    { символ╕чне посилання на каталог не в╕дкрива╓ться як каталог }
    fpSymlink(PChar(Root + '/sub'), PChar(Root + '/lnk'));
{$IFDEF UNIX}
    fpSymlink(PChar(Root + '/sub'), PChar(Root + '/lnk'));
{$ENDIF}
    LnkOk := False;
    if Fs.List('/', E) then
      for K := 0 to High(E) do
        if (E[K].Name = 'lnk') and (not E[K].IsDir) then LnkOk := True;
{$IFDEF UNIX}
    Check(#$D3#$D0#$D2#$C1#$D7#$D6#$CE#$D1' '#$E6#$F3': '#$D0#$CF#$D3#$C9#$CC#$C1#$CE#$CE#$D1' '#$CE#$C1' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4#$D4#$D8#$D3#$D1' '#$D1#$CB' '#$C6#$C1#$CA#$CC', '#$C1' '#$CE#$C5' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7'', LnkOk and Fs.IsDir('/sub'));
{$ENDIF}
{$ENDIF}
    { демонстрац╕йна ФС лиша╓ться зм╕нюваною }
    Check(#$C4#$C5#$CD#$CF#$CE#$D3#$D4#$D2#$C1#$C3#$A6#$CA#$CE#$C1' '#$E6#$F3' '#$CE#$C5' '#$CC#$C9#$DB#$C5' '#$C4#$CC#$D1' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1'', not SampleCommander.Fs.ReadOnly);
  finally
    Cm.Free;
    Fs.Free;
    for I := 1 to EntryMax + 20 do
      DeleteFile(Root + '/many/f' + IntToStr(1000 + I) + '.txt');
    RemoveDir(Root + '/many');
    DeleteFile(Root + '/lnk');
    DeleteFile(Root + '/a.txt');
    DeleteFile(Root + '/sub/b.txt');
    RemoveDir(Root + '/sub');
    RemoveDir(Root + '/empty');
    RemoveDir(Root);
  end;
end;

procedure WriteTextFile(const P: string; const S: string);
var
  F: TFileStream;
begin
  F := TFileStream.Create(P, fmCreate);
  try
    if Length(S) > 0 then
      F.WriteBuffer(S[1], Length(S));
  finally
    F.Free;
  end;
end;

const
  SampleParams =
    '(boot-parameters' + #10 + '  (version 1)' + #10 + '  (label "GNU with Linux-Libre 7.3.5")' + #10 +
    '  (root-device (uuid dce #vu8(56 175 76 152)))' + #10 +
    '  (kernel "/gnu/store/4rrm9snh-linux-libre-7.3.5/bzImage")' + #10 +
    '  (kernel-arguments ("console=tty0" "console=ttyS0,115200" "vt.global_cursor_default=0"))' + #10 +
    '  (initrd "/gnu/store/b0948l7w-raw-initrd/initrd.cpio.gz"))';

function SampleManifest(N: LongInt; const Ver: string): string;
var
  I: LongInt;
begin
  Result := ';; This file was automatically generated and is for internal use only.' + #10 +
    ';; It cannot be passed to the ''--manifest'' option.' + #10 + #10 +
    '(manifest' + #10 + '  (version ' + Ver + ')' + #10 + '  (packages' + #10 + '    (';
  for I := 1 to N do
    Result := Result + '("pkg' + IntToStr(100 + I) + '" "1.' + IntToStr(I) + '" "out" "/gnu/store/abc-pkg' +
      IntToStr(100 + I) + '" (search-paths (("PATH" ("bin") ":" directory #f))))' + #10 + '     ';
  Result := Result + ')))';
end;

procedure HostHwSelfTest;
var
  Root: string;
  Prov: THostHwProvider;
  S: THwSnapshot;
  Dirs: array[0..6] of string;
  I: LongInt;
begin
  Root := IncludeTrailingPathDelimiter(GetTempDir) + 'vy-hw-test';
  Dirs[0] := Root + '/sys/block/sda/device';
  Dirs[1] := Root + '/sys/block/nvme0n1/device';
  Dirs[2] := Root + '/sys/block/loop0';
  Dirs[3] := Root + '/sys/block/sr0';
  Dirs[4] := Root + '/sys/block/sdb';
  Dirs[5] := Root + '/sys/firmware/efi';
  Dirs[6] := Root + '/proc';
  for I := 0 to 6 do
    ForceDirectories(Dirs[I]);
  WriteTextFile(Root + '/sys/block/sda/size', '2097152' + #10);
  WriteTextFile(Root + '/sys/block/sda/removable', '0' + #10);
  WriteTextFile(Root + '/sys/block/sda/device/model', 'QEMU HARDDISK   ' + #10);
  WriteTextFile(Root + '/sys/block/nvme0n1/size', '1000' + #10);
  WriteTextFile(Root + '/sys/block/nvme0n1/device/name', 'Samsung' + #10);
  WriteTextFile(Root + '/sys/block/sdb/size', '8' + #10);
  WriteTextFile(Root + '/sys/block/sdb/removable', '1' + #10);
  WriteTextFile(Root + '/sys/block/loop0/size', '99' + #10);
  WriteTextFile(Root + '/sys/block/sr0/size', '99' + #10);
  WriteTextFile(Root + '/proc/meminfo', 'MemTotal:        2097152 kB' + #10 + 'MemFree: 1 kB' + #10);
  WriteTextFile(Root + '/proc/cpuinfo', 'processor' + #9 + ': 0' + #10 + 'model name' + #9 + ': Test CPU @ 1GHz' + #10);
  Prov := THostHwProvider.Create(Root);
  try
    S := Prov.Snapshot;
    Check(#$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1': loop, sr '#$A6' '#$D0#$CF#$C4#$A6#$C2#$CE#$A6' '#$CE#$C5' '#$D7#$D7#$C1#$D6#$C1#$C0#$D4#$D8#$D3#$D1' '#$C4#$C9#$D3#$CB#$C1#$CD#$C9'', (Length(S.Disks) = 3) and HostIsRealDisk('sda') and
          (not HostIsRealDisk('loop0')) and (not HostIsRealDisk('zram0')) and (not HostIsRealDisk('dm-1')) and
          (not HostIsRealDisk('.x')));
    Check(#$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1': '#$C4#$C9#$D3#$CB#$C9' '#$D7#$D0#$CF#$D2#$D1#$C4#$CB#$CF#$D7#$C1#$CE#$A6' '#$DA#$C1' '#$CE#$C1#$DA#$D7#$CF#$C0', sda '#$CD#$C1#$A4' '#$D2#$CF#$DA#$CD#$A6#$D2' '#$D5' '#$C2#$C1#$CA#$D4#$C1#$C8' '#$A6' '#$CD#$CF#$C4#$C5#$CC#$D8' '#$C2#$C5#$DA' '#$D0#$D2#$CF#$C2#$A6#$CC#$A6#$D7'',
          (S.Disks[0].Name = '/dev/nvme0n1') and (S.Disks[1].Name = '/dev/sda') and (S.Disks[1].SizeBytes = Int64(2097152) * 512) and
          (S.Disks[1].Model = 'QEMU HARDDISK') and (not S.Disks[1].Removable));
    Check(#$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1': '#$CE#$C1#$DA#$D7#$C1' '#$C2#$C5#$D2#$C5#$D4#$D8#$D3#$D1' '#$DA' device/name, '#$CB#$CF#$CC#$C9' model '#$CE#$C5#$CD#$C1#$A4', '#$C1' removable=1 '#$DA#$C1#$D0#$C1#$CD''''#$D1#$D4#$CF#$D7#$D5#$A4#$D4#$D8#$D3#$D1'',
          (S.Disks[0].Model = 'Samsung') and (S.Disks[2].Name = '/dev/sdb') and S.Disks[2].Removable);
    Check(#$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1': '#$D0#$C1#$CD''''#$D1#$D4#$D8' '#$D5' '#$ED#$A6#$E2', '#$D0#$D2#$CF#$C3#$C5#$D3#$CF#$D2' '#$A6' '#$D0#$D2#$CF#$DB#$C9#$D7#$CB#$C1'', (S.MemoryMiB = 2048) and (S.CpuModel = 'Test CPU @ 1GHz') and (S.Firmware = 'uefi'));
    Check(#$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1': '#$DA#$D7#$A6#$D4#$D5' '#$CE#$C5#$CD#$C1#$A4', '#$C3#$A6#$CC#$D8' '#$CE#$C5' '#$CF#$C2#$D2#$C1#$CE#$CF', '#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$C3#$A6#$C0' '#$C4#$C9#$D3#$CB#$A6#$D7' '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF'',
          (S.Report = hrsMissing) and (S.SelectedDiskIndex = -1) and (S.ProfileSlug = '') and (not S.Disks[0].IdentityEvaluated) and
          (not HwAllowsProfile(S)));
    RemoveDir(Root + '/sys/firmware/efi');
    S := Prov.Snapshot;
    Check(#$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1': '#$C2#$C5#$DA' /sys/firmware/efi '#$D0#$D2#$CF#$DB#$C9#$D7#$CB#$C1' bios', S.Firmware = 'bios');
  finally
    Prov.Free;
  end;
  Prov := THostHwProvider.Create(Root + '/'#$CE#$C5#$CD#$C1'');
  try
    S := Prov.Snapshot;
    Check(#$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1': '#$C2#$C5#$DA' /sys '#$A6' /proc '#$DA#$CE#$A6#$CD#$CF#$CB' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA', '#$C1' '#$CE#$C5' '#$D0#$C1#$C4#$C1#$A4'',
          (Length(S.Disks) = 0) and (S.MemoryMiB = 0) and (S.CpuModel = '') and (S.Report = hrsMissing));
  finally
    Prov.Free;
  end;
  DeleteFile(Root + '/sys/block/sda/size'); DeleteFile(Root + '/sys/block/sda/removable'); DeleteFile(Root + '/sys/block/sda/device/model');
  DeleteFile(Root + '/sys/block/nvme0n1/size'); DeleteFile(Root + '/sys/block/nvme0n1/device/name');
  DeleteFile(Root + '/sys/block/sdb/size'); DeleteFile(Root + '/sys/block/sdb/removable');
  DeleteFile(Root + '/sys/block/loop0/size'); DeleteFile(Root + '/sys/block/sr0/size');
  DeleteFile(Root + '/proc/meminfo'); DeleteFile(Root + '/proc/cpuinfo');
  for I := 0 to 6 do
    RemoveDir(Dirs[I]);
  RemoveDir(Root + '/sys/block/sda'); RemoveDir(Root + '/sys/block/nvme0n1'); RemoveDir(Root + '/sys/block');
  RemoveDir(Root + '/sys/firmware'); RemoveDir(Root + '/sys'); RemoveDir(Root);
end;

procedure HwProfileSelfTest;
const
  Sha = '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
  Good = '{"schema":"wsm-profile-evidence/2","profile":{"vendor":"Acme","model":"Laptop 1","slug":"acme/laptop-1"},' +
    '"report_id":"hwcheck-20261214220509-422","report_schema_version":"1.0.0","isa_level":"x86-64-v2",' +
    '"verified_on":"2026-12-14","verified_by":"local agent",' +
    '"verified_functions":[{"name":"boot","status":"pass","evidence":["artifacts/boot.log"]},{"name":"wifi","status":"fail"}],' +
    '"known_limitations":["wifi is broken"],"not_assessed":["suspend"],' +
    '"profile_source":{"path":"profile.scm","sha256":"' + Sha + '"},' +
    '"artifacts":[{"kind":"functional-test-log","path":"artifacts/boot.log","sha256":"' + Sha + '"}],' +
    '"hardware_signature":{"pci_ids":["1af4:1043","8086:2922"],"match":"all"}}';
var
  Info: THwProfileInfo;
  Snap: THwSnapshot;
  Prov: THostHwProvider;
  Root, Dir, Bad: string;
  M: THwModList;

  function Mut(const From, To_: string): string;
  begin
    Result := HwProfileCheck(StringReplace(Good, From, To_, []), Info);
  end;

  procedure Put(const Path, Body: string);
  begin
    with TStringList.Create do
    try
      Add(Body);
      SaveToFile(Path);
    finally
      Free;
    end;
  end;

begin
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8': '#$D0#$D2#$C9#$C4#$C1#$D4#$CE#$A6' '#$C4#$CF#$CB#$C1#$DA#$C9' '#$D0#$D2#$C9#$CA#$CD#$C1#$C0#$D4#$D8#$D3#$D1' '#$CA' '#$C4#$C1#$C0#$D4#$D8' '#$D0#$CF#$CC#$D1'',
        (HwProfileCheck(Good, Info) = '') and (Info.Slug = 'acme/laptop-1') and (Info.PassCount = 1) and
    (Length(Info.PciIds) = 2) and (Length(Info.KnownLimitations) = 1) and (Length(Info.NotAssessed) = 1));
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8': '#$A6#$CE#$DB#$C1' '#$D3#$C8#$C5#$CD#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Mut('wsm-profile-evidence/2', 'wsm-profile-evidence/3') <> '');
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8': '#$C2#$C5#$DA' '#$D6#$CF#$C4#$CE#$CF#$C7#$CF' pass '#$C3#$C5' '#$C7#$A6#$D0#$CF#$D4#$C5#$DA#$C1'', Mut('"status":"pass"', '"status":"not-assessed"') <> '');
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8': '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' not_assessed '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Mut('"not_assessed":["suspend"]', '"not_assessed":[]') <> '');
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8': '#$DB#$CC#$D1#$C8' '#$C1#$D2#$D4#$C5#$C6#$C1#$CB#$D4#$D5' '#$CE#$C1#$C7#$CF#$D2#$D5' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Mut('"artifacts/boot.log","sha', '"../boot.log","sha') <> '');
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8': '#$C1#$C2#$D3#$CF#$CC#$C0#$D4#$CE#$C9#$CA' '#$DB#$CC#$D1#$C8' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Mut('"path":"artifacts/boot.log"', '"path":"/etc/passwd"') <> '');
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8': '#$D0#$CF#$C7#$C1#$CE#$C9#$CA' sha256 '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Mut('"sha256":"' + Sha + '"}],', '"sha256":"zz"}],') <> '');
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8': slug '#$D5' '#$D7#$C5#$CC#$C9#$CB#$C9#$C8' '#$CC#$A6#$D4#$C5#$D2#$C1#$C8' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Mut('"slug":"acme/laptop-1"', '"slug":"Acme/Laptop"') <> '');
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8': '#$D0#$A6#$C4#$D0#$C9#$D3' '#$CE#$C5' '#$D7' '#$CE#$C9#$D6#$CE#$D8#$CF#$CD#$D5' '#$D2#$C5#$C7#$A6#$D3#$D4#$D2#$A6' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Mut('"1af4:1043"', '"1AF4:1043"') <> '');
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8': '#$C2#$C5#$DA' '#$D0#$A6#$C4#$D0#$C9#$D3#$D5' '#$CE#$C5' '#$DA#$A6#$D3#$D4#$C1#$D7#$CC#$D1#$A4#$D4#$D8#$D3#$D1' '#$C1#$D7#$D4#$CF#$CD#$C1#$D4#$C9#$DE#$CE#$CF'', Mut(',"hardware_signature"', ',"x_sig"') <> '');
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8': '#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$C9#$CA' JSON '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', HwProfileCheck(Copy(Good, 1, 200), Info) <> '');
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8': pci id '#$DA' modalias',
        (HwPciIdOf('pci:v00001AF4d00001043sv00001AF4sd00000040bc01sc00i00') = '1af4:1043') and
    (HwPciIdOf('usb:v0781p5567') = '') and (HwPciIdOf('pci:v1') = ''));
  HwProfileCheck(Good, Info);
  SetLength(M, 2);
  M[0] := 'pci:v00001AF4d00001043sv00001AF4sd00000040bc01sc00i00';
  M[1] := 'pci:v00008086d00002922sv00000000sd00000000bc01sc06i01';
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8': all '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1', '#$CB#$CF#$CC#$C9' '#$A4' '#$CF#$C2#$C9#$C4#$D7#$C1'', HwProfileMatches(Info, M));
  SetLength(M, 1);
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8': all '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1', '#$CB#$CF#$CC#$C9' '#$C2#$D2#$C1#$CB#$D5#$A4' '#$CF#$C4#$CE#$CF#$C7#$CF'', not HwProfileMatches(Info, M));
  Info.MatchAny := True;
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8': any '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$CF#$C4#$CE#$C9#$CD'', HwProfileMatches(Info, M));
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8': '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$CE#$C1#$C2#$A6#$D2' '#$D0#$D2#$C9#$D3#$D4#$D2#$CF#$A7#$D7' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1'', not HwProfileMatches(Info, nil));

  { ╤дентичн╕сть диска: за target_disk проф╕лю. }
  Check(#$C4#$C9#$D3#$CB': '#$C2#$C5#$DA' target_disk '#$A6#$C4#$C5#$CE#$D4#$C9#$DE#$CE#$A6#$D3#$D4#$D8' '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C0#$A4#$D4#$D8#$D3#$D1'',
        (HwProfileCheck(Good, Info) = '') and not Info.HasTargetDisk);
  Check(#$C4#$C9#$D3#$CB': target_disk '#$D2#$CF#$DA#$C2#$C9#$D2#$C1#$A4#$D4#$D8#$D3#$D1'',
        (Mut('"hardware_signature"', '"target_disk":{"model":"Samsung SSD 860","size_bytes":500107862016},"hardware_signature"') = '') and
    Info.HasTargetDisk and (Info.DiskSize = 500107862016) and (Info.DiskModel = 'Samsung SSD 860'));
  Check(#$C4#$C9#$D3#$CB': target_disk '#$C2#$C5#$DA' '#$D2#$CF#$DA#$CD#$A6#$D2#$D5' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
        Mut('"hardware_signature"', '"target_disk":{"model":"X"},"hardware_signature"') <> '');
  Check(#$C4#$C9#$D3#$CB': '#$C4#$D2#$CF#$C2#$CF#$D7#$C9#$CA' '#$C1#$C2#$CF' '#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA' '#$D2#$CF#$DA#$CD#$A6#$D2' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
        (Mut('"hardware_signature"', '"target_disk":{"model":"X","size_bytes":1.5},"hardware_signature"') <> '') and
    (Mut('"hardware_signature"', '"target_disk":{"model":"X","size_bytes":0},"hardware_signature"') <> ''));
  Mut('"hardware_signature"', '"target_disk":{"model":"Samsung SSD 860","size_bytes":500107862016},"hardware_signature"');
  Snap := Default(THwSnapshot);
  SetLength(Snap.Disks, 4);
  Snap.Disks[0].Model := 'samsung ssd 860 ';  Snap.Disks[0].SizeBytes := 500107862016;
  Snap.Disks[1].Model := 'Samsung SSD 860';   Snap.Disks[1].SizeBytes := 500107862017;
  Snap.Disks[2].Model := 'Other';             Snap.Disks[2].SizeBytes := 500107862016;
  Snap.Disks[3].Model := 'Samsung SSD 860';   Snap.Disks[3].SizeBytes := 500107862016; Snap.Disks[3].Removable := True;
  HwProfileEvaluateDisks(Info, Snap);
  Check(#$C4#$C9#$D3#$CB': '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$CC#$C9#$DB#$C5' '#$D4#$CF#$DE#$CE#$C1' '#$CD#$CF#$C4#$C5#$CC#$D8' '#$A6' '#$D2#$CF#$DA#$CD#$A6#$D2'; '#$DA#$CE#$A6#$CD#$CE#$C9#$CA' '#$CE#$A6#$CB#$CF#$CC#$C9'',
        Snap.Disks[0].IdentityEvaluated and Snap.Disks[0].IdentityMatched and
    Snap.Disks[1].IdentityEvaluated and not Snap.Disks[1].IdentityMatched and
    not Snap.Disks[2].IdentityMatched and not Snap.Disks[3].IdentityMatched);
  HwProfileCheck(Good, Info);
  HwProfileEvaluateDisks(Info, Snap);
  Check(#$C4#$C9#$D3#$CB': '#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$C2#$C5#$DA' target_disk '#$D2#$CF#$C2#$C9#$D4#$D8' '#$C4#$C9#$D3#$CB#$C9' '#$CE#$C5#$CF#$C3#$A6#$CE#$C5#$CE#$C9#$CD#$C9'',
        not Snap.Disks[0].IdentityEvaluated and not Snap.Disks[0].IdentityMatched);

  { ╤з тимчасового кореня: проф╕ль на м╕сц╕, пристро╖ на м╕сц╕. }
  Root := GetTempDir + 'vy-hw-prof';
  Dir := Root + '/etc/wsm/profiles/hardware/acme/laptop-1';
  ForceDirectories(Dir);
  ForceDirectories(Root + '/sys/bus/pci/devices/0000:00:01.0');
  ForceDirectories(Root + '/sys/bus/pci/devices/0000:00:1f.2');
  Put(Root + '/sys/bus/pci/devices/0000:00:01.0/modalias', 'pci:v00001AF4d00001043sv00001AF4sd00000040bc01sc00i00');
  Put(Root + '/sys/bus/pci/devices/0000:00:1f.2/modalias', 'pci:v00008086d00002922sv00000000sd00000000bc01sc06i01');
  Put(Dir + '/evidence.json', Good);
  Prov := THostHwProvider.Create(Root);
  try
    Snap := Prov.Snapshot;
  finally
    Prov.Free;
  end;
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8': '#$D0#$D2#$CF#$D7#$C1#$CA#$C4#$C5#$D2' '#$DA#$CE#$C1#$C8#$CF#$C4#$C9#$D4#$D8' '#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$DA#$C1' '#$D0#$A6#$C4#$D0#$C9#$D3#$CF#$CD' PCI',
        (Snap.ProfileSlug = 'acme/laptop-1') and Snap.ProfileHasEvidence and Snap.ProfileMatchesReport);
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8': '#$CF#$C2#$CD#$C5#$D6#$C5#$CE#$CE#$D1' '#$CA' "'#$CE#$C5' '#$CF#$C3#$A6#$CE#$C0#$D7#$C1#$CC#$CF#$D3#$D8'" '#$C4#$CF#$C8#$CF#$C4#$D1#$D4#$D8', '#$A6#$DA' '#$DA#$C1#$D3#$D4#$C5#$D2#$C5#$D6#$C5#$CE#$CE#$D1#$CD' '#$D0#$D2#$CF' '#$D3#$D5#$CD#$C9'',
        (Length(Snap.KnownLimitations) = 1) and (Length(Snap.NotAssessed) = 2) and
    (Pos(#$D3#$D5#$CD#$C9'', Snap.NotAssessed[1]) > 0));
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8': '#$C4#$C9#$D3#$CB' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$CE#$C5#$CF#$C3#$A6#$CE#$C5#$CE#$C9#$CA' '#$C2#$C5#$DA' target_disk, '#$D4#$CF#$D6' '#$CB#$D2#$CF#$CB' '#$C3#$A6#$CC#$A6' '#$DA#$C1#$CB#$D2#$C9#$D4#$C9#$CA'',
        (Length(Snap.Disks) = 0) or not Snap.Disks[0].IdentityEvaluated);

  { Диск з╕ зн╕мка sysfs зб╕га╓ться з target_disk проф╕лю (той самий шлях, що в жив╕й систем╕). }
  ForceDirectories(Root + '/sys/block/sda/device');
  Put(Root + '/sys/block/sda/size', '131072');
  Put(Root + '/sys/block/sda/removable', '0');
  Put(Root + '/sys/block/sda/device/model', 'QEMU HARDDISK   ');
  Put(Dir + '/evidence.json', StringReplace(Good, '"hardware_signature"',
    '"target_disk":{"model":"QEMU HARDDISK","size_bytes":67108864},"hardware_signature"', []));
  Prov := THostHwProvider.Create(Root);
  try
    Snap := Prov.Snapshot;
  finally
    Prov.Free;
  end;
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8': '#$C4#$C9#$D3#$CB' '#$A6#$DA' sysfs '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' target_disk ('#$CD#$CF#$C4#$C5#$CC#$D8' '#$A6#$DA' '#$D0#$D2#$CF#$C2#$A6#$CC#$C1#$CD#$C9', 131072 '#$D3#$C5#$CB#$D4#$CF#$D2#$A6#$D7')',
        (Length(Snap.Disks) = 1) and Snap.Disks[0].IdentityEvaluated and Snap.Disks[0].IdentityMatched and
    (HwUsableDiskCount(Snap) = 1));
  DeleteFile(Root + '/sys/block/sda/size'); DeleteFile(Root + '/sys/block/sda/removable');
  DeleteFile(Root + '/sys/block/sda/device/model');
  RemoveDir(Root + '/sys/block/sda/device'); RemoveDir(Root + '/sys/block/sda'); RemoveDir(Root + '/sys/block');
  Put(Dir + '/evidence.json', Good);

  Put(Dir + '/evidence.json', StringReplace(Good, '"8086:2922"', '"8086:ffff"', []));
  Prov := THostHwProvider.Create(Root);
  try
    Snap := Prov.Snapshot;
  finally
    Prov.Free;
  end;
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8': '#$A6#$CE#$DB#$C5' '#$DA#$C1#$CC#$A6#$DA#$CF' '#$CE#$C5' '#$C2#$C5#$D2#$C5' '#$DE#$D5#$D6#$C9#$CA' '#$D0#$D2#$CF#$C6#$A6#$CC#$D8'', (Snap.ProfileSlug = '') and not Snap.ProfileHasEvidence);

  Put(Dir + '/evidence.json', StringReplace(Good, 'acme/laptop-1', 'acme/other', []));
  Prov := THostHwProvider.Create(Root);
  try
    Snap := Prov.Snapshot;
  finally
    Prov.Free;
  end;
  Bad := Snap.ProfileEvidenceSource;
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8': '#$CB#$C1#$D4#$C1#$CC#$CF#$C7' '#$A6' slug '#$CD#$D5#$D3#$D1#$D4#$D8' '#$DA#$C2#$A6#$C7#$C1#$D4#$C9#$D3#$D1', '#$D0#$D2#$C9#$DE#$C9#$CE#$C1' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4#$D4#$D8#$D3#$D1'',
        (Snap.ProfileSlug = '') and (Pos('slug', Bad) > 0));

  DeleteFile(Dir + '/evidence.json');
  DeleteFile(Root + '/sys/bus/pci/devices/0000:00:01.0/modalias');
  DeleteFile(Root + '/sys/bus/pci/devices/0000:00:1f.2/modalias');
  RemoveDir(Dir); RemoveDir(Root + '/etc/wsm/profiles/hardware/acme');
  RemoveDir(Root + '/etc/wsm/profiles/hardware'); RemoveDir(Root + '/etc/wsm/profiles');
  RemoveDir(Root + '/etc/wsm'); RemoveDir(Root + '/etc');
  RemoveDir(Root + '/sys/bus/pci/devices/0000:00:01.0'); RemoveDir(Root + '/sys/bus/pci/devices/0000:00:1f.2');
  RemoveDir(Root + '/sys/bus/pci/devices'); RemoveDir(Root + '/sys/bus/pci'); RemoveDir(Root + '/sys/bus');
  RemoveDir(Root + '/sys'); RemoveDir(Root);
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8': '#$D3#$C1#$CD#$CF#$D4#$C5#$D3#$D4' '#$CE#$C5' '#$CC#$C9#$DB#$C9#$D7' '#$D4#$C9#$CD#$DE#$C1#$D3#$CF#$D7#$C9#$C8' '#$C6#$C1#$CA#$CC#$A6#$D7'', not DirectoryExists(Root));
end;

procedure HwModulesSelfTest;
const
  { Рядки справжньо╖ бази модул╕в Guix (linux-libre 7.3.5), не вигадан╕. }
  Aliases = '# Aliases extracted from modules themselves.' + #10 +
    'alias virtio:d00000002v* virtio_blk' + #10 +
    'alias pci:v*d*sv*sd*bc01sc06i01* ahci' + #10 +
    'alias pci:v00001B4Bd00009123sv*sd*bc01sc06i01* ahci' + #10 +
    'alias pci:v*d*sv*sd*bc01sc08i02* nvme' + #10 +
    'alias pci:v*d*sv*sd*bc0Csc03i30* xhci_pci' + #10 +
    'alias usb:v*p*d*dc*dsc*dp*ic08isc06ip50in* uas' + #10 +
    'alias usb:v*p*d*dc*dsc*dp*ic08isc06ip50in* usb_storage' + #10 +
    'alias pci:v*d*sv*sd*bc03sc00i00* nouveau' + #10 +
    'alias crypto-twofish-asm twofish_x86_64' + #10;
  Builtin = 'kernel/drivers/block/virtio_blk.ko' + #10;
var
  M: THwModList;
  Mods: THwModList;
  Text, Dir, Root: string;
  I: LongInt;
  Has: Boolean;

  function Has_(const Name: string): Boolean;
  var
    K: LongInt;
  begin
    Result := False;
    for K := 0 to High(Mods) do
      if Mods[K] = Name then
        Result := True;
  end;

begin
  Check(#$DA#$C1#$CC#$A6#$DA#$CF': * ? '#$A6' '#$CE#$C1#$C2#$A6#$D2' '#$D5' '#$DA#$D2#$C1#$DA#$CB#$D5'',
        HwFnMatch('pci:v*d*bc01sc06i01*', 'pci:v00008086d00002922sv00001AF4sd00001100bc01sc06i01') and
    HwFnMatch('a?c', 'abc') and not HwFnMatch('a?c', 'ac') and HwFnMatch('[a-c]x', 'bx') and
    not HwFnMatch('[!a-c]x', 'bx') and HwFnMatch('*', '') and not HwFnMatch('abc', 'abcd'));
  Check(#$DA#$C1#$CC#$A6#$DA#$CF': '#$D5' initrd '#$D0#$CF#$D4#$D2#$A6#$C2#$CE#$A6' '#$CE#$C1#$CB#$CF#$D0#$C9#$DE#$D5#$D7#$C1#$DE#$A6', USB-'#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$C5#$D2#$C9' '#$CA' virtio-'#$C2#$CC#$CF#$CB', '#$C1' '#$C7#$D2#$C1#$C6#$A6#$CB#$C1' '#$CE#$A6'',
        HwInitrdWanted('pci:v00008086d00002922sv00001AF4sd00001100bc01sc06i01') and
    HwInitrdWanted('pci:v00008086d00001E31sv00000000sd00000000bc0Csc03i30') and
    HwInitrdWanted('usb:v0781p5567d0100dc00dsc00dp00ic08isc06ip50in00') and
    HwInitrdWanted('virtio:d00000002v00001AF4') and
    not HwInitrdWanted('pci:v000010DEd00001C82sv00000000sd00000000bc03sc00i00') and
    not HwInitrdWanted('pci:v00008086d000015B8sv00000000sd00000000bc02sc00i00') and
    not HwInitrdWanted('virtio:d00000001v00001AF4'));
  SetLength(M, 5);
  M[0] := 'pci:v00008086d00002922sv00001AF4sd00001100bc01sc06i01';
  M[1] := 'pci:v00008086d00001E31sv00000000sd00000000bc0Csc03i30';
  M[2] := 'pci:v000010DEd00001C82sv00000000sd00000000bc03sc00i00';
  M[3] := 'virtio:d00000002v00001AF4';
  M[4] := 'usb:v0781p5567d0100dc00dsc00dp00ic08isc06ip50in00';
  Mods := HwModulesFor(M, Aliases, Builtin);
  Check(#$DA#$C1#$CC#$A6#$DA#$CF': '#$CD#$CF#$C4#$D5#$CC#$A6' '#$C4#$CC#$D1' SATA, xHCI '#$CA' USB-'#$CE#$C1#$CB#$CF#$D0#$C9#$DE#$D5#$D7#$C1#$DE#$C1'; '#$D7#$C2#$D5#$C4#$CF#$D7#$C1#$CE#$C9#$CA' virtio_blk '#$A6' '#$C7#$D2#$C1#$C6#$A6#$CB#$C1' '#$CE#$C5' '#$C2#$C5#$D2#$D5#$D4#$D8#$D3#$D1'',
        (Length(Mods) = 4) and Has_('ahci') and Has_('xhci_pci') and Has_('usb_storage') and Has_('uas') and
    not Has_('virtio_blk') and not Has_('nouveau'));
  Check(#$DA#$C1#$CC#$A6#$DA#$CF': '#$C2#$C5#$DA' '#$D0#$D2#$C9#$D3#$D4#$D2#$CF#$A7#$D7' '#$CD#$CF#$C4#$D5#$CC#$A6#$D7' '#$CE#$C5#$CD#$C1#$A4'', Length(HwModulesFor(nil, Aliases, Builtin)) = 0);
  Check(#$DA#$C1#$CC#$A6#$DA#$CF': '#$D7#$A6#$C4#$C2#$C9#$D4#$CF#$CB' '#$CD#$C1#$A4' 16 '#$DA#$CE#$C1#$CB#$A6#$D7'',
        (HwFingerprint(M) <> '') and (Length(HwFingerprint(M)) = 16));
  Mods := nil;
  SetLength(Mods, 6);
  Mods[0] := M[4]; Mods[1] := M[3]; Mods[2] := M[2]; Mods[3] := M[1]; Mods[4] := M[0]; Mods[5] := M[0];
  Check(#$DA#$C1#$CC#$A6#$DA#$CF': '#$D4#$CF#$CA' '#$D3#$C1#$CD#$C9#$CA' '#$CE#$C1#$C2#$A6#$D2' '#$D7' '#$A6#$CE#$DB#$CF#$CD#$D5' '#$D0#$CF#$D2#$D1#$C4#$CB#$D5' '#$C4#$C1#$A4' '#$D4#$CF#$CA' '#$D3#$C1#$CD#$C9#$CA' '#$D7#$A6#$C4#$C2#$C9#$D4#$CF#$CB'', HwFingerprint(Mods) = HwFingerprint(M));
  Mods[5] := 'pci:v00008086d00009999sv00000000sd00000000bc01sc06i01';
  Check(#$DA#$C1#$CC#$A6#$DA#$CF': '#$A6#$CE#$DB#$C9#$CA' '#$D0#$D2#$C9#$D3#$D4#$D2#$A6#$CA' '#$C4#$C1#$A4' '#$A6#$CE#$DB#$C9#$CA' '#$D7#$A6#$C4#$C2#$C9#$D4#$CF#$CB'', HwFingerprint(Mods) <> HwFingerprint(M));

  { З╕ справжнього каталогу sys: тимчасове дерево з modalias ╕ базою модул╕в. }
  Root := GetTempDir + 'vy-hw-mod';
  ForceDirectories(Root + '/sys/bus/pci/devices/0000:00:1f.2');
  ForceDirectories(Root + '/sys/bus/usb/devices/1-1');
  ForceDirectories(Root + '/run/booted-system/kernel/lib/modules/7.3.5-gnu');
  with TStringList.Create do
  try
    Text := M[0]; Add(Text); SaveToFile(Root + '/sys/bus/pci/devices/0000:00:1f.2/modalias');
    Clear; Add(M[4]); SaveToFile(Root + '/sys/bus/usb/devices/1-1/modalias');
    Clear; Add(Aliases); SaveToFile(Root + '/run/booted-system/kernel/lib/modules/7.3.5-gnu/modules.alias');
  finally
    Free;
  end;
  Mods := HwCollectModaliases(Root);
  Check(#$DA#$C1#$CC#$A6#$DA#$CF': modalias '#$DE#$C9#$D4#$C1#$C0#$D4#$D8#$D3#$D1' '#$DA' pci '#$A6' usb', Length(Mods) = 2);
  Check(#$DA#$C1#$CC#$A6#$DA#$CF': '#$C2#$C1#$DA#$C1' '#$CD#$CF#$C4#$D5#$CC#$A6#$D7' '#$DA#$CE#$C1#$C8#$CF#$C4#$C9#$D4#$D8#$D3#$D1' '#$D7' '#$D3#$C9#$D3#$D4#$C5#$CD#$A6', '#$DD#$CF' '#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C9#$CC#$C1#$D3#$D8'',
        HwFindModuleDb(Root, Dir) and (Pos('7.3.5-gnu', Dir) > 0));
  Check(#$DA#$C1#$CC#$A6#$DA#$CF': '#$C2#$C1#$DA#$C1' '#$CD#$CF#$C4#$D5#$CC#$A6#$D7' '#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$D1' '#$D0#$A6#$C4' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CD' '#$CB#$CF#$D2#$C5#$CE#$C5#$CD'', not HwFindModuleDb(Root + '/nope', Dir));

  Mods := HwModulesFor(Mods, Aliases, Builtin);
  Text := HwRenderScheme('uefi', Mods, 'abcdef0123456789', #$C2#$C1#$DA#$C1': '#$D4#$C5#$D3#$D4'');
  Check(#$DA#$C1#$CC#$A6#$DA#$CF': hardware.scm '#$CD#$C1#$A4' '#$D7#$A6#$C4#$C2#$C9#$D4#$CF#$CB', '#$D2#$C5#$D6#$C9#$CD' '#$A6' '#$CD#$CF#$C4#$D5#$CC#$A6', '#$A6' '#$CE#$C5' '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' '#$DB#$CC#$D1#$C8#$D5' '#$DE#$C9' '#$A6#$CD#$C5#$CE#$A6' '#$CD#$C1#$DB#$C9#$CE#$C9'',
        (Pos('"abcdef0123456789"', Text) > 0) and (Pos('"uefi"', Text) > 0) and (Pos('"ahci"', Text) > 0) and
    (Pos('"usb_storage"', Text) > 0) and (Pos('define-module (wsm hardware generated)', Text) > 0) and
    (Pos('/home', Text) = 0));
  DeleteFile(Root + '/sys/bus/pci/devices/0000:00:1f.2/modalias');
  DeleteFile(Root + '/sys/bus/usb/devices/1-1/modalias');
  DeleteFile(Root + '/run/booted-system/kernel/lib/modules/7.3.5-gnu/modules.alias');
  RemoveDir(Root + '/run/booted-system/kernel/lib/modules/7.3.5-gnu');
  RemoveDir(Root + '/run/booted-system/kernel/lib/modules');
  RemoveDir(Root + '/run/booted-system/kernel/lib');
  RemoveDir(Root + '/run/booted-system/kernel');
  RemoveDir(Root + '/run/booted-system');
  RemoveDir(Root + '/run');
  RemoveDir(Root + '/sys/bus/pci/devices/0000:00:1f.2'); RemoveDir(Root + '/sys/bus/pci/devices');
  RemoveDir(Root + '/sys/bus/pci'); RemoveDir(Root + '/sys/bus/usb/devices/1-1');
  RemoveDir(Root + '/sys/bus/usb/devices'); RemoveDir(Root + '/sys/bus/usb');
  RemoveDir(Root + '/sys/bus'); RemoveDir(Root + '/sys'); RemoveDir(Root);
  I := 0; Has := I = 0;
  Check(#$DA#$C1#$CC#$A6#$DA#$CF': '#$D5#$D3#$D1' '#$C4#$CF#$D2#$CF#$C7#$C1' '#$DA' '#$D4#$C9#$CD#$DE#$C1#$D3#$CF#$D7#$CF#$C7#$CF' '#$CB#$CF#$D2#$C5#$CE#$D1' '#$C4#$C1#$A4' hardware.scm '#$C1#$C2#$CF' '#$DE#$C5#$D3#$CE#$D5' '#$D0#$CF#$CD#$C9#$CC#$CB#$D5'',
        not HwBuildScheme(Root + '/nope', Text, Dir) and (Dir <> '') and (Text = ''));
  Check(#$DA#$C1#$CC#$A6#$DA#$CF': '#$D3#$C1#$CD#$CF#$D4#$C5#$D3#$D4' '#$CE#$C5' '#$CC#$C9#$DB#$C9#$D7' '#$D4#$C9#$CD#$DE#$C1#$D3#$CF#$D7#$C9#$C8' '#$C6#$C1#$CA#$CC#$A6#$D7'', Has and not DirectoryExists(Root));
end;

procedure HwReportSelfTest;
const
  Good = '{"schema_version":"1.0.0","report_id":"hwcheck-20261214220509-422","collected_at":"2026-12-14T22:05:09Z",' +
    '"environment":{"architecture":"x86_64","kernel_release":"6.1","boot_mode":"uefi","virtualization":"unknown"},' +
    '"collectors":[{"name":"wsm-hwcheck","available":true,"scope":"unprivileged-read-only"}],' +
    '"privacy":{"profile":"strict-local","network_upload_performed":false,"sensitive_identifiers_included":false,' +
    '"network_requests_performed":false},"devices":[{"device_id":"a"},{"device_id":"b"}]}';
var
  Info: THwReportInfo;
  Snap: THwSnapshot;
  Root: string;
  Prov: THostHwProvider;

  function Bad(const From, To_: string): string;
  begin
    Result := HwReportCheck(StringReplace(Good, From, To_, []), Info);
  end;

begin
  Check(#$DA#$D7#$A6#$D4': '#$D0#$D2#$C9#$C4#$C1#$D4#$CE#$C9#$CA' '#$DA#$D7#$A6#$D4' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1' '#$CA' '#$C4#$C1#$A4' '#$D0#$CF#$CC#$D1'',
        (HwReportCheck(Good, Info) = '') and (Info.ReportId = 'hwcheck-20261214220509-422') and
        (Info.SchemaVersion = '1.0.0') and (Info.BootMode = 'uefi') and (Info.Architecture = 'x86_64') and
        (Info.DeviceCount = 2));
  Check(#$DA#$D7#$A6#$D4': '#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$C9#$CA' JSON '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Pos('JSON', HwReportCheck('{"a":', Info)) > 0);
  Check(#$DA#$D7#$A6#$D4': '#$CE#$C5' '#$CF#$C2''''#$A4#$CB#$D4' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', HwReportCheck('[]', Info) <> '');
  Check(#$DA#$D7#$A6#$D4': '#$D3#$C8#$C5#$CD#$C1' 2.x '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D0#$CF#$D1#$D3#$CE#$C5#$CE#$CE#$D1#$CD'', Pos(#$CE#$C5#$D0#$A6#$C4#$D4#$D2#$C9#$CD#$D5#$D7#$C1#$CE#$C1'', Bad('"1.0.0"', '"2.0.0"')) > 0);
  Check(#$DA#$D7#$A6#$D4': '#$C2#$C5#$DA' schema_version', Bad('"schema_version":"1.0.0",', '') <> '');
  Check(#$DA#$D7#$A6#$D4': '#$C2#$C5#$DA' report_id', Pos('report_id', Bad('"report_id":"hwcheck-20261214220509-422",', '')) > 0);
  Check(#$DA#$D7#$A6#$D4': '#$CB#$CF#$D2#$CF#$D4#$CB#$C9#$CA' report_id', Pos('report_id', Bad('hwcheck-20261214220509-422', 'short')) > 0);
  Check(#$DA#$D7#$A6#$D4': '#$C2#$C5#$DA' collected_at', Pos('collected_at', Bad('"collected_at":"2026-12-14T22:05:09Z",', '')) > 0);
  Check(#$DA#$D7#$A6#$D4': boot_mode '#$D0#$CF#$DA#$C1' '#$D0#$C5#$D2#$C5#$CC#$A6#$CB#$CF#$CD'', Pos('boot_mode', Bad('"uefi"', '"weird"')) > 0);
  Check(#$DA#$D7#$A6#$D4': '#$C2#$C5#$DA' devices', Pos('devices', Bad(',"devices":[{"device_id":"a"},{"device_id":"b"}]', '')) > 0);
  Check(#$DA#$D7#$A6#$D4': '#$C2#$C5#$DA' collectors', Pos('collectors', Bad('"collectors":[{"name":"wsm-hwcheck","available":true,"scope":"unprivileged-read-only"}],', '')) > 0);
  Check(#$DA#$D7#$A6#$D4': '#$D7#$A6#$C4#$D0#$D2#$C1#$D7#$CB#$C1' '#$D7' '#$CD#$C5#$D2#$C5#$D6#$D5' '#$DA#$C1#$C2#$CF#$D2#$CF#$CE#$D1#$A4' '#$DA#$D7#$A6#$D4'',
        Pos('privacy', Bad('"network_upload_performed":false', '"network_upload_performed":true')) > 0);
  Check(#$DA#$D7#$A6#$D4': '#$CD#$C5#$D2#$C5#$D6#$C5#$D7#$A6' '#$DA#$C1#$D0#$C9#$D4#$C9' '#$DA#$C1#$C2#$CF#$D2#$CF#$CE#$D1#$C0#$D4#$D8' '#$DA#$D7#$A6#$D4'',
        Pos('privacy', Bad('"network_requests_performed":false', '"network_requests_performed":true')) > 0);
  Check(#$DA#$D7#$A6#$D4': '#$DE#$D5#$D4#$CC#$C9#$D7#$A6' '#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$C9' '#$DA#$C1#$C2#$CF#$D2#$CF#$CE#$D1#$C0#$D4#$D8' '#$DA#$D7#$A6#$D4'',
        Pos('privacy', Bad('"sensitive_identifiers_included":false', '"sensitive_identifiers_included":true')) > 0);
  Check(#$DA#$D7#$A6#$D4': '#$C2#$C5#$DA' privacy', Pos('privacy', Bad('"privacy":{"profile":"strict-local",', '"x":{')) > 0);

  HwReportCheck(Good, Info);
  Snap := SyntheticNoReport;
  HwReportApply(Info, True, Snap);
  Check(#$DA#$D7#$A6#$D4': '#$D5' '#$C3#$D8#$CF#$CD#$D5' '#$D3#$C5#$C1#$CE#$D3#$A6' '#$D3#$D7#$A6#$D6#$C9#$CA', '#$DA' '#$D0#$D2#$CF#$DB#$C9#$D7#$CB#$CF#$C0' '#$DA#$A6' '#$DA#$D7#$A6#$D4#$D5'',
        (Snap.Report = hrsFresh) and (Snap.Firmware = 'uefi') and (Snap.ReportId = Info.ReportId) and
        (Pos('2 PCI', Snap.ReportSource) > 0));
  Snap := SyntheticNoReport;
  HwReportApply(Info, False, Snap);
  Check(#$DA#$D7#$A6#$D4': '#$C2#$C5#$DA' '#$C4#$CF#$CB#$C1#$DA#$D5' '#$D3#$C5#$C1#$CE#$D3#$D5' '#$DA#$C1#$D3#$D4#$C1#$D2#$A6#$CC#$C9#$CA'', Snap.Report = hrsStale);

  Root := IncludeTrailingPathDelimiter(GetTempDir) + 'vy-hw-test2';
  ForceDirectories(Root + '/run/wsm');
  ForceDirectories(Root + '/proc');
  WriteTextFile(Root + '/run/wsm/hwcheck.json', Good);
  Prov := THostHwProvider.Create(Root);
  try
    Snap := Prov.Snapshot;
    Check(#$DA#$D7#$A6#$D4': '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' /run '#$D2#$CF#$C2#$C9#$D4#$D8' '#$DA#$CE#$A6#$CD#$CF#$CB' '#$D3#$D7#$A6#$D6#$C9#$CD'', (Snap.Report = hrsFresh) and (Snap.ReportId = Info.ReportId));
    WriteTextFile(Root + '/run/wsm/hwcheck.json', '{"schema_version":"1.0.0"}');
    Snap := Prov.Snapshot;
    Check(#$DA#$D7#$A6#$D4': '#$DA#$A6#$D0#$D3#$CF#$D7#$C1#$CE#$C9#$CA' '#$DA#$D7#$A6#$D4' '#$CC#$C9#$DB#$C1#$A4' "'#$DA#$D7#$A6#$D4#$D5' '#$CE#$C5#$CD#$C1#$A4'" '#$A6' '#$CB#$C1#$D6#$C5' '#$DE#$CF#$CD#$D5'',
          (Snap.Report = hrsMissing) and (Pos(#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', Snap.ReportSource) > 0));
    DeleteFile(Root + '/run/wsm/hwcheck.json');
    Snap := Prov.Snapshot;
    Check(#$DA#$D7#$A6#$D4': '#$C2#$C5#$DA' '#$C6#$C1#$CA#$CC#$D5' '#$DA#$D7#$A6#$D4#$D5' '#$CE#$C5#$CD#$C1#$A4'', Snap.Report = hrsMissing);
  finally
    Prov.Free;
  end;
end;

procedure InstallerPlanSelfTest;
var
  Hw: THwSnapshot;
  Sum, Dig, Dig2, Why, Root: string;
  Snap: THwSnapshot;
  Prov: THostHwProvider;

  procedure Put(const Path, Body: string);
  begin
    with TStringList.Create do
    try
      Add(Body);
      SaveToFile(Path);
    finally
      Free;
    end;
  end;

begin
  Hw := Default(THwSnapshot);
  Hw.Firmware := 'uefi';
  SetLength(Hw.Disks, 1);
  Hw.Disks[0].Name := '/dev/sda';
  Hw.Disks[0].SizeBytes := Int64(64) * 1024 * 1024 * 1024;
  Hw.Disks[0].HoldsKnown := True;
  Why := InstallerPlanPreview(Hw, 0, Sum, Dig);
  Check(#$D0#$CC#$C1#$CE': '#$D7#$A6#$CC#$D8#$CE#$C9#$CA' '#$C4#$C9#$D3#$CB' 64 '#$E7#$A6#$E2' '#$D3#$CB#$CC#$C1#$C4#$C1#$A4#$D4#$D8#$D3#$D1'', (Why = '') and (Pos('wsm-esp', Sum) > 0) and (Pos('wsm-root', Sum) > 0) and
    (Copy(Dig, 1, 8) = 'fnv1a64:') and (Length(Dig) = 24));
  InstallerPlanPreview(Hw, 0, Sum, Dig2);
  Check(#$D0#$CC#$C1#$CE': '#$D7#$A6#$C4#$C2#$C9#$D4#$CF#$CB' '#$D3#$D4#$C1#$C2#$A6#$CC#$D8#$CE#$C9#$CA'', Dig = Dig2);
  Hw.Firmware := 'bios';
  InstallerPlanPreview(Hw, 0, Sum, Dig2);
  Check(#$D0#$CC#$C1#$CE': '#$A6#$CE#$DB#$C1' '#$D0#$D2#$CF#$DB#$C9#$D7#$CB#$C1' '#$C4#$C1#$A4' '#$A6#$CE#$DB#$C9#$CA' '#$D7#$A6#$C4#$C2#$C9#$D4#$CF#$CB' '#$CA' bios-'#$D2#$CF#$DA#$C4#$A6#$CC'', (Dig <> Dig2) and (Pos('wsm-bios-boot', Sum) > 0));
  Hw.Firmware := 'uefi';
  Hw.Disks[0].HoldsKnown := False;
  Check(#$D0#$CC#$C1#$CE': '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$CF', '#$DE#$C9' '#$C4#$C9#$D3#$CB' '#$D4#$D2#$C9#$CD#$C1#$A4' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5', '#$D0#$CC#$C1#$CE#$D5' '#$CE#$C5#$CD#$C1'',
        (InstallerPlanPreview(Hw, 0, Sum, Dig) <> '') and (Sum = '') and (Dig = ''));
  Hw.Disks[0].HoldsKnown := True;
  Hw.Disks[0].HoldsRunning := True;
  Check(#$D0#$CC#$C1#$CE': '#$C4#$C9#$D3#$CB' '#$DA#$A6' '#$D3#$C9#$D3#$D4#$C5#$CD#$CF#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', InstallerPlanPreview(Hw, 0, Sum, Dig) <> '');
  Hw.Disks[0].HoldsRunning := False;
  Hw.Disks[0].SizeBytes := Int64(8) * 1024 * 1024 * 1024;
  Check(#$D0#$CC#$C1#$CE': '#$DA#$C1#$CD#$C1#$CC#$C9#$CA' '#$C4#$C9#$D3#$CB' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', InstallerPlanPreview(Hw, 0, Sum, Dig) <> '');
  Hw.Disks[0].SizeBytes := Int64(64) * 1024 * 1024 * 1024;
  Hw.Disks[0].Name := '/dev/sda1';
  Check(#$D0#$CC#$C1#$CE': '#$D2#$CF#$DA#$C4#$A6#$CC' '#$CE#$C5' '#$A4' '#$C3#$A6#$CC#$CC#$C0'', InstallerPlanPreview(Hw, 0, Sum, Dig) <> '');
  Hw.Disks[0].Name := '/dev/nvme0n1';
  Check(#$D0#$CC#$C1#$CE': nvme '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1', nvme0n1p1 '#$CE#$A6'',
        (InstallerPlanPreview(Hw, 0, Sum, Dig) = '') and not InstallerPlanWholeDevice('/dev/nvme0n1p1') and
    not InstallerPlanWholeDevice('/dev/loop0') and InstallerPlanWholeDevice('/dev/mmcblk0') and
    not InstallerPlanWholeDevice('/dev/mmcblk0p1'));
  Check(#$D0#$CC#$C1#$CE': '#$C4#$C9#$D3#$CB' '#$D0#$CF#$DA#$C1' '#$D3#$D0#$C9#$D3#$CB#$CF#$CD'', InstallerPlanPreview(Hw, 5, Sum, Dig) <> '');

  { Який диск трима╓ кор╕нь, визнача╓ться з mountinfo ╕ файл╕в dev у sysfs. }
  Root := GetTempDir + 'vyplan' + IntToStr(GetProcessID);
  ForceDirectories(Root + '/proc/self');
  ForceDirectories(Root + '/sys/block/sda/sda1');
  ForceDirectories(Root + '/sys/block/vda/vda2');
  Put(Root + '/sys/block/sda/size', '134217728');
  Put(Root + '/sys/block/vda/size', '134217728');
  Put(Root + '/sys/block/sda/dev', '8:0');
  Put(Root + '/sys/block/sda/sda1/dev', '8:1');
  Put(Root + '/sys/block/vda/dev', '254:0');
  Put(Root + '/sys/block/vda/vda2/dev', '254:2');
  Put(Root + '/proc/self/mountinfo', '24 1 254:2 / / rw,relatime shared:1 - ext4 /dev/vda2 rw');
  Prov := THostHwProvider.Create(Root);
  try
    Snap := Prov.Snapshot;
  finally
    Prov.Free;
  end;
  Check(#$D0#$CC#$C1#$CE': '#$CB#$CF#$D2#$A6#$CE#$D8' '#$CE#$C1' vda2, '#$CF#$D4#$D6#$C5' vda '#$D4#$D2#$C9#$CD#$C1#$A4' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5', sda '#$D7#$A6#$CC#$D8#$CE#$C9#$CA'',
        (Length(Snap.Disks) = 2) and Snap.Disks[0].HoldsKnown and not Snap.Disks[0].HoldsRunning and
    Snap.Disks[1].HoldsRunning);
  Put(Root + '/proc/self/mountinfo', '24 1 253:0 / / rw,relatime shared:1 - ext4 /dev/mapper/root rw');
  Prov := THostHwProvider.Create(Root);
  try
    Snap := Prov.Snapshot;
  finally
    Prov.Free;
  end;
  Check(#$D0#$CC#$C1#$CE': '#$CB#$CF#$D2#$A6#$CE#$D8' '#$D0#$CF#$DA#$C1' '#$C4#$C9#$D3#$CB#$C1#$CD#$C9' (dm) '#$CC#$C9#$DB#$C1#$A4' '#$D3#$D4#$C1#$CE' '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CD', '#$C1' '#$CE#$C5' '#$D7#$A6#$CC#$D8#$CE#$C9#$CD'',
        (Length(Snap.Disks) = 2) and not Snap.Disks[0].HoldsKnown and not Snap.Disks[1].HoldsKnown);
  DeleteFile(Root + '/sys/block/sda/size'); DeleteFile(Root + '/sys/block/vda/size');
  DeleteFile(Root + '/sys/block/sda/dev'); DeleteFile(Root + '/sys/block/sda/sda1/dev');
  DeleteFile(Root + '/sys/block/vda/dev'); DeleteFile(Root + '/sys/block/vda/vda2/dev');
  DeleteFile(Root + '/proc/self/mountinfo');
  RemoveDir(Root + '/sys/block/sda/sda1'); RemoveDir(Root + '/sys/block/vda/vda2');
  RemoveDir(Root + '/sys/block/sda'); RemoveDir(Root + '/sys/block/vda'); RemoveDir(Root + '/sys/block');
  RemoveDir(Root + '/sys'); RemoveDir(Root + '/proc/self'); RemoveDir(Root + '/proc'); RemoveDir(Root);
end;

procedure InstallerEvidenceSelfTest;
var
  Hw: THwSnapshot;
  Ev: TInstallerEvidence;
begin
  Hw := SyntheticVerified;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check(#$C4#$CF#$CB#$C1#$DA#$C9': '#$DA#$D7#$A6#$D4', '#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$A6' '#$C4#$C9#$D3#$CB' '#$DA#$A6' '#$DA#$CE#$A6#$CD#$CB#$C1' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$C0#$D4#$D8' '#$CB#$D2#$CF#$CB#$C9' '#$C4#$CF' '#$C3#$A6#$CC#$A6'',
        InstallerStepAllowsNext(isHardware, Hw, Ev) and InstallerStepAllowsNext(isProfile, Hw, Ev) and
    InstallerStepAllowsNext(isTarget, Hw, Ev));
  Check(#$C4#$CF#$CB#$C1#$DA#$C9': '#$D0#$CC#$C1#$CE#$D5' '#$CA' '#$DA#$C7#$CF#$C4#$C9' '#$CE#$C5#$CD#$C1#$A4', '#$D4#$CF#$D6' '#$DA#$C7#$CF#$C4#$C1' '#$DA#$C1#$CB#$D2#$C9#$D4#$C1'',
        not Ev.PlanPreviewAvailable and not InstallerStepAllowsNext(isConsent, Hw, Ev));
  Check(#$C4#$CF#$CB#$C1#$DA#$C9': '#$C2#$C5#$DA' '#$D7#$A6#$C4#$CF#$CD#$CF#$D3#$D4#$C5#$CA' '#$D0#$D2#$CF' '#$C4#$C9#$D3#$CB' '#$DA#$A6' '#$D3#$C9#$D3#$D4#$C5#$CD#$CF#$C0' '#$D0#$CC#$C1#$CE' '#$D7#$A6#$C4#$CD#$CF#$D7#$CC#$D1#$A4' '#$DA' '#$D0#$D2#$C9#$DE#$C9#$CE#$CF#$C0'',
        (Ev.PlanRefusal <> '') and (Ev.PlanDigest = '') and (Ev.PlanSummary = ''));
  Hw.Disks[0].HoldsKnown := True;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check(#$C4#$CF#$CB#$C1#$DA#$C9': '#$C4#$C9#$D3#$CB' '#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$A6' '#$D7#$A6#$CC#$D8#$CE#$C9#$CA', '#$D0#$CC#$C1#$CE' '#$A4', '#$C1' '#$DA#$C7#$CF#$C4#$C1' '#$D7#$D3#$C5' '#$CF#$C4#$CE#$CF' '#$DA#$C1#$CB#$D2#$C9#$D4#$C1'',
        Ev.PlanPreviewAvailable and (Ev.PlanDigest <> '') and (Ev.PlanRefusal = '') and
    not InstallerStepAllowsNext(isConsent, Hw, Ev));
  Hw := SyntheticNoReport;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check(#$C4#$CF#$CB#$C1#$DA#$C9': '#$C2#$C5#$DA' '#$DA#$D7#$A6#$D4#$D5' '#$CB#$D2#$CF#$CB' "'#$EF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1'" '#$DA#$C1#$CB#$D2#$C9#$D4#$C9#$CA'', not InstallerStepAllowsNext(isHardware, Hw, Ev));
  Hw := SyntheticNoProfile;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check(#$C4#$CF#$CB#$C1#$DA#$C9': '#$C2#$C5#$DA' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0' '#$DA#$C1#$CB#$D2#$C9#$D4#$C9#$CA' '#$CB#$D2#$CF#$CB' "'#$F0#$D2#$CF#$C6#$A6#$CC#$D8'"',
        InstallerStepAllowsNext(isHardware, Hw, Ev) and not InstallerStepAllowsNext(isProfile, Hw, Ev));
  Hw := SyntheticVerified;
  Hw.Disks[0].IdentityMatched := False;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check(#$C4#$CF#$CB#$C1#$DA#$C9': '#$C4#$C9#$D3#$CB', '#$DD#$CF' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D0#$D2#$CF#$C6#$A6#$CC#$C5#$CD', '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$C3#$A6#$CC#$D8'',
        not InstallerStepAllowsNext(isTarget, Hw, Ev));
end;

procedure InstallerAppSelfTest;
var
  Wm: TWm;
  Dmg: TRegion;
  N1, N2: LongInt;
begin
  WmInit(Wm, 480, 270);
  SetLength(Dmg, 0);
  Check(#$A6#$CE#$D3#$D4#$C1#$CC#$D1#$D4#$CF#$D2': '#$D7#$A6#$CB#$CE#$C1' '#$DD#$C5' '#$CE#$C5#$CD#$C1#$A4'', WmFindApp(Wm, AppInstaller) < 0);
  InstallerAppOpen(Wm, Dmg);
  Check(#$A6#$CE#$D3#$D4#$C1#$CC#$D1#$D4#$CF#$D2': '#$A6#$CB#$CF#$CE#$CB#$C1' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$D7#$A6#$CB#$CE#$CF'', WmFindApp(Wm, AppInstaller) >= 0);
  N1 := Wm.Count;
  InstallerAppOpen(Wm, Dmg);
  N2 := Wm.Count;
  Check(#$A6#$CE#$D3#$D4#$C1#$CC#$D1#$D4#$CF#$D2': '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1' '#$CE#$C5' '#$C4#$CF#$C4#$C1#$A4' '#$D7#$A6#$CB#$CE#$C1'', N1 = N2);
  Check(#$A6#$CE#$D3#$D4#$C1#$CC#$D1#$D4#$CF#$D2': '#$DE#$D5#$D6#$C1' '#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$CE#$C5' '#$D3#$D0#$CF#$D6#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1'',
        not InstallerAppCommand(Wm, AppInstaller + 1, CmdAppBase, Dmg));
  WmCloseApp(Wm, AppInstaller, Dmg);
  InstallerAppTake(Wm, Dmg);
  InstallerAppOpen(Wm, Dmg);
  Check(#$A6#$CE#$D3#$D4#$C1#$CC#$D1#$D4#$CF#$D2': '#$D0#$A6#$D3#$CC#$D1' '#$DA#$C1#$CB#$D2#$C9#$D4#$D4#$D1' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA#$CE#$CF#$D7#$D5'', WmFindApp(Wm, AppInstaller) >= 0);
  WmCloseApp(Wm, AppInstaller, Dmg);
  InstallerAppTake(Wm, Dmg);
end;

function TestStorageLine(Index: LongInt; out Line: string): Boolean;
begin
  Line := '';
  Result := True;
  case Index of
    0: Line := #$E4#$C9#$D3#$CB' 00:03.0: '#$DE#$C9#$D4#$C1#$CE#$CE#$D1'';
    1: Line := 'SATA 00:1f.2: '#$C4#$C9#$D3#$CB' 1, '#$DE#$C9#$D4#$C1#$CE#$CE#$D1'';
    2: Line := 'NVMe 00:04.0: '#$C4#$C9#$D3#$CB', '#$DE#$C9#$D4#$C1#$CE#$CE#$D1'';
  else
    Result := False;
  end;
end;

procedure SysInfoSelfTest;
var
  Info: TSysInfo;
  Wm: TWm;
  Dmg: TRegion;
  Root, Err: string;
  I: LongInt;
  Big: Boolean;
begin
  Check('Guix: '#$D2#$D1#$C4#$CB#$C9'-'#$CB#$CF#$CD#$C5#$CE#$D4#$C1#$D2#$A6' '#$D0#$D2#$C9#$C2#$C9#$D2#$C1#$C0#$D4#$D8#$D3#$D1', '#$CB#$CF#$C4' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1'',
        SysStripComments(';; a' + #10 + '  ;; b' + #10 + '(x ";")' + #10) = '(x ";")' + #10);
  FillChar(Info, SizeOf(Info), 0);
  Check('Guix: parameters '#$C4#$C1#$A4' '#$D0#$A6#$C4#$D0#$C9#$D3', '#$D1#$C4#$D2#$CF' '#$CA' '#$DE#$C9#$D3#$CC#$CF' '#$C1#$D2#$C7#$D5#$CD#$C5#$CE#$D4#$A6#$D7'',
        (SysParseParameters(SampleParams, Info) = '') and (Info.Label_ = 'GNU with Linux-Libre 7.3.5') and
        (Info.Kernel = 'Linux-Libre 7.3.5') and (Info.ArgCount = 3));
  Check('Guix: parameters '#$DA' '#$DE#$D5#$D6#$C9#$CD' '#$D7#$C9#$D2#$C1#$DA#$CF#$CD', '#$C2#$C5#$DA' '#$D0#$A6#$C4#$D0#$C9#$D3#$D5' '#$CA' '#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$C9#$CA' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$C0#$D4#$D8#$D3#$D1'',
        (SysParseParameters('(hello world)', Info) <> '') and
        (SysParseParameters('(boot-parameters (version 1))', Info) <> '') and
        (SysParseParameters('(boot-parameters (version 1) (label "x"', Info) <> '') and
        (SysParseParameters('', Info) <> ''));
  Check('Guix: manifest '#$D7#$C5#$D2#$D3#$A6#$A7' 4 '#$DA' '#$CB#$CF#$CD#$C5#$CE#$D4#$C1#$D2#$D1#$CD#$C9' '#$CA' '#$D7#$CB#$CC#$C1#$C4#$C5#$CE#$C9#$CD#$C9' search-paths '#$D2#$CF#$DA#$A6#$C2#$D2#$C1#$CE#$CF'',
        (SysParseManifest(SampleManifest(3, '4'), Info) = '') and (Info.PkgTotal = 3) and
        (Info.PkgCount = 3) and (Info.Pkg[0].Name = 'pkg101') and (Info.Pkg[2].Version = '1.3'));
  Check('Guix: manifest '#$D7#$C5#$D2#$D3#$A6#$A7' 3 '#$D4#$C5#$D6' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1'', SysParseManifest(SampleManifest(1, '3'), Info) = '');
  Check('Guix: '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$D7#$C5#$D2#$D3#$A6#$D1', '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D0#$C5#$D2#$C5#$CC#$A6#$CB' '#$A6' '#$CE#$C5' manifest '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$C0#$D4#$D8#$D3#$D1'',
        (SysParseManifest(SampleManifest(2, '9'), Info) <> '') and
        (SysParseManifest(SampleManifest(0, '4'), Info) <> '') and
        (SysParseManifest('(parameters)', Info) <> ''));
  Check('Guix: 150 '#$D0#$C1#$CB#$C5#$D4#$A6#$D7' '#$CC#$A6#$DE#$C1#$D4#$D8#$D3#$D1' '#$D7#$D3#$A6', '#$C1' '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$CE#$C5' '#$C2#$A6#$CC#$D8#$DB#$C5' '#$DA#$C1' '#$CD#$C5#$D6#$D5'',
        (SysParseManifest(SampleManifest(150, '4'), Info) = '') and (Info.PkgTotal = 150) and (Info.PkgCount = SyMaxPkgs));
  Check('Guix: '#$CE#$CF#$CD#$C5#$D2' '#$D0#$CF#$CB#$CF#$CC#$A6#$CE#$CE#$D1' '#$DA' '#$CE#$C1#$DA#$D7#$C9' '#$D0#$CF#$D3#$C9#$CC#$C1#$CE#$CE#$D1'',
        (SysGenNumber('system-12-link') = 12) and (SysGenNumber('system--link') = -1) and
        (SysGenNumber('system-x-link') = -1) and (SysGenNumber('profile-3-link') = -1) and
        (SysGenNumber('system-1234567890-link') = -1));
  { справжн╕ файли в тимчасовому корен╕ }
  Root := IncludeTrailingPathDelimiter(GetTempDir) + 'vy-sys-test';
  ForceDirectories(Root + '/run/current-system/profile');
  ForceDirectories(Root + '/var/guix/profiles');
  WriteTextFile(Root + '/run/current-system/parameters', SampleParams);
  WriteTextFile(Root + '/run/current-system/profile/manifest', SampleManifest(20, '4'));
  WriteTextFile(Root + '/var/guix/profiles/system-1-link', 'x');
  WriteTextFile(Root + '/var/guix/profiles/system-3-link', 'x');
  WriteTextFile(Root + '/var/guix/profiles/other', 'x');
  try
    Err := SysRead(Root, Info);
    Check('Guix: SysRead '#$DE#$C9#$D4#$C1#$A4' '#$C6#$C1#$CA#$CC#$C9' '#$DA' '#$CB#$CF#$D2#$C5#$CE#$D1'', (Err = '') and (Info.PkgTotal = 20) and (Info.Kernel = 'Linux-Libre 7.3.5'));
    Check('Guix: '#$D0#$CF#$CB#$CF#$CC#$A6#$CE#$CE#$D1' '#$D2#$C1#$C8#$D5#$C0#$D4#$D8#$D3#$D1' '#$DA#$C1' '#$CE#$C1#$DA#$D7#$CF#$C0', '#$A6#$CE#$DB#$A6' '#$C6#$C1#$CA#$CC#$C9' '#$A6#$C7#$CE#$CF#$D2#$D5#$C0#$D4#$D8#$D3#$D1'',
          (Info.GenCount = 2) and (Info.Gen = 3));
    Check('Guix: '#$C2#$C5#$DA' '#$C6#$C1#$CA#$CC#$A6#$D7' SysRead '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$D0#$CF#$CD#$C9#$CC#$CB#$D5', '#$C1' '#$CE#$C5' '#$D0#$C1#$C4#$C1#$A4'',
          SysRead(Root + '/'#$CE#$C5#$CD#$C1'', Info) <> '');
    Err := SysRead(Root, Info);
    { стор╕нка }
    WmInit(Wm, 480, 270);
    SetLength(Dmg, 0);
    WmSystemShow(Wm, Info, '', Dmg);
    Check(#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' "'#$F3#$C9#$D3#$D4#$C5#$CD#$C1'": 4 '#$D3#$CC#$D5#$D6#$C2#$CF#$D7#$C9#$C8' '#$D2#$D1#$C4#$CB#$C9', 11 '#$D0#$C1#$CB#$C5#$D4#$A6#$D7' '#$A6' '#$D2#$D1#$C4#$CF#$CB' '#$D0#$D2#$CF' '#$D2#$C5#$DB#$D4#$D5'',
          (Wm.SysId <> 0) and (Wm.SysDlg.Ctl[1].ItemCount = 16) and
          (Pos(#$DD#$C5' 9', string(Wm.SysDlg.Ctl[1].Items[15])) > 0));
    Big := True;
    for I := 0 to Wm.SysDlg.Ctl[1].ItemCount - 1 do
      if Length(string(Wm.SysDlg.Ctl[1].Items[I])) >= 45 then Big := False;
    Check(#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' "'#$F3#$C9#$D3#$D4#$C5#$CD#$C1'": '#$D6#$CF#$C4#$C5#$CE' '#$D2#$D1#$C4#$CF#$CB' '#$CE#$C5' '#$D7#$D0#$C9#$D2#$C1#$A4#$D4#$D8#$D3#$D1' '#$D7' '#$CD#$C5#$D6#$D5' '#$C5#$CC#$C5#$CD#$C5#$CE#$D4#$C1' '#$D3#$D0#$C9#$D3#$CB#$D5'', Big);
    Wm.SysDlg.Result := 2;
    WmSystemTake(Wm, Dmg);
    Check(#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' "'#$F3#$C9#$D3#$D4#$C5#$CD#$C1'": "'#$FA#$C1#$CB#$D2#$C9#$D4#$C9'" '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$D7#$A6#$CB#$CE#$CF'', Wm.SysId = 0);
    { рядок про диск з хука ядра (K6): без хука стор╕нка не зм╕ню╓ться, з хуком рядок ╕де другим }
    Err := SysRead(Root, Info);
    OsSetStorageHook(@TestStorageLine);
    try
      WmSystemShow(Wm, Info, '', Dmg);
      Check(#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' "'#$F3#$C9#$D3#$D4#$C5#$CD#$C1'": '#$C8#$D5#$CB' '#$D3#$C8#$CF#$D7#$C9#$DD#$C1' '#$C4#$CF#$C4#$C1#$A4' '#$D2#$D1#$C4#$CB#$C9' '#$D0#$D2#$CF' '#$C4#$C9#$D3#$CB#$C9' '#$CF#$C4#$D2#$C1#$DA#$D5' '#$D0#$A6#$D3#$CC#$D1' '#$D1#$C4#$D2#$C1', '#$D3#$D0#$C9#$D3#$CF#$CB' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C0#$A4#$D4#$D8#$D3#$D1'',
            (Wm.SysId <> 0) and (Wm.SysDlg.Ctl[1].ItemCount = 16) and
            (Pos(#$DD#$C5' 12', string(Wm.SysDlg.Ctl[1].Items[15])) > 0) and
            (Pos(#$F1#$C4#$D2#$CF': ', string(Wm.SysDlg.Ctl[1].Items[0])) = 1) and
            (string(Wm.SysDlg.Ctl[1].Items[1]) = #$E4#$C9#$D3#$CB' 00:03.0: '#$DE#$C9#$D4#$C1#$CE#$CE#$D1'') and
            (string(Wm.SysDlg.Ctl[1].Items[2]) = 'SATA 00:1f.2: '#$C4#$C9#$D3#$CB' 1, '#$DE#$C9#$D4#$C1#$CE#$CE#$D1'') and
            (string(Wm.SysDlg.Ctl[1].Items[3]) = 'NVMe 00:04.0: '#$C4#$C9#$D3#$CB', '#$DE#$C9#$D4#$C1#$CE#$CE#$D1''));
      Wm.SysDlg.Result := 2;
      WmSystemTake(Wm, Dmg);
      WmSystemShow(Wm, Info, #$CE#$C5#$CD#$C1' '#$C6#$C1#$CA#$CC#$A6#$D7'', Dmg);
      Check(#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' "'#$F3#$C9#$D3#$D4#$C5#$CD#$C1'": '#$C4#$C9#$D3#$CB' '#$D7#$C9#$C4#$CE#$CF' '#$CA' '#$D4#$CF#$C4#$A6', '#$CB#$CF#$CC#$C9' '#$D3#$D4#$C1#$CE#$D5' Guix '#$CE#$C5#$CD#$C1#$A4' ('#$D4#$C1#$CB' '#$D5' '#$D1#$C4#$D2#$A6')',
            (Wm.SysDlg.Ctl[1].ItemCount = 4) and (Pos(#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA'', string(Wm.SysDlg.Ctl[1].Items[0])) > 0) and
            (string(Wm.SysDlg.Ctl[1].Items[1]) = #$E4#$C9#$D3#$CB' 00:03.0: '#$DE#$C9#$D4#$C1#$CE#$CE#$D1'') and
            (string(Wm.SysDlg.Ctl[1].Items[2]) = 'SATA 00:1f.2: '#$C4#$C9#$D3#$CB' 1, '#$DE#$C9#$D4#$C1#$CE#$CE#$D1'') and
            (string(Wm.SysDlg.Ctl[1].Items[3]) = 'NVMe 00:04.0: '#$C4#$C9#$D3#$CB', '#$DE#$C9#$D4#$C1#$CE#$CE#$D1''));
      Wm.SysDlg.Result := 2;
      WmSystemTake(Wm, Dmg);
    finally
      OsSetStorageHook(nil);
    end;
    WmSystemShow(Wm, Info, '', Dmg);
    Check(#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' "'#$F3#$C9#$D3#$D4#$C5#$CD#$C1'": '#$D0#$A6#$D3#$CC#$D1' '#$DA#$CE#$D1#$D4#$D4#$D1' '#$C8#$D5#$CB#$C1' '#$D2#$D1#$C4#$CB#$C1' '#$D0#$D2#$CF' '#$C4#$C9#$D3#$CB' '#$CE#$C5#$CD#$C1'',
          (Wm.SysDlg.Ctl[1].ItemCount = 16) and (Pos(#$E4#$C9#$D3#$CB'', string(Wm.SysDlg.Ctl[1].Items[1])) = 0));
    Wm.SysDlg.Result := 2;
    WmSystemTake(Wm, Dmg);
    Wm.SysRoot := Root;
    WmSystemOpen(Wm, Dmg);
    Check(#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' "'#$F3#$C9#$D3#$D4#$C5#$CD#$C1'": Open '#$DE#$C9#$D4#$C1#$A4' '#$DA' '#$CB#$CF#$D2#$C5#$CE#$D1', '#$D0#$C5#$D2#$DB#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$D0#$D2#$CF' '#$D1#$C4#$D2#$CF'',
          (Wm.SysId <> 0) and (Pos(#$F1#$C4#$D2#$CF': Linux-Libre', string(Wm.SysDlg.Ctl[1].Items[0])) = 1));
    Wm.SysRoot := Root + '/'#$CE#$C5#$CD#$C1'';
    Wm.SysDlg.Result := 1;
    WmSystemTake(Wm, Dmg);
    Check(#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' "'#$F3#$C9#$D3#$D4#$C5#$CD#$C1'": "'#$EF#$CE#$CF#$D7#$C9#$D4#$C9'" '#$C2#$C5#$DA' '#$C6#$C1#$CA#$CC#$A6#$D7' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$D0#$CF#$CD#$C9#$CC#$CB#$D5'',
          (Wm.SysId <> 0) and (Wm.SysDlg.Ctl[1].ItemCount = 1) and (Pos(#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA'', string(Wm.SysDlg.Ctl[1].Items[0])) > 0));
    Wm.SysDlg.Result := 2;
    WmSystemTake(Wm, Dmg);
    SetLength(Dmg, 0);
    WmSettingsOpen(Wm, Dmg);
    Check(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1': '#$C4#$C5#$D3#$D1#$D4#$C9#$CA' '#$D0#$D5#$CE#$CB#$D4' "'#$F3#$C9#$D3#$D4#$C5#$CD#$C1'" '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$D5'',
          (Wm.SetDlg.Ctl[1].ItemCount = 12) and (Wm.SetDlg.Ctl[1].Items[9] = #$F3#$C9#$D3#$D4#$C5#$CD#$C1''));
    Wm.SetDlg.Ctl[1].Sel := 9;
    Wm.SetDlg.Result := 1;
    WmSettingsTake(Wm, Dmg);
    Check(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1': "'#$F3#$C9#$D3#$D4#$C5#$CD#$C1'" '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$D5' '#$D3#$C9#$D3#$D4#$C5#$CD#$C9'', Wm.SysId <> 0);
  finally
    DeleteFile(Root + '/run/current-system/parameters');
    DeleteFile(Root + '/run/current-system/profile/manifest');
    DeleteFile(Root + '/var/guix/profiles/system-1-link');
    DeleteFile(Root + '/var/guix/profiles/system-3-link');
    DeleteFile(Root + '/var/guix/profiles/other');
    RemoveDir(Root + '/run/current-system/profile');
    RemoveDir(Root + '/run/current-system');
    RemoveDir(Root + '/run');
    RemoveDir(Root + '/var/guix/profiles');
    RemoveDir(Root + '/var/guix');
    RemoveDir(Root + '/var');
    RemoveDir(Root);
  end;
end;

procedure ViewerSelfTest;
var
  Root, S: string;
  Fs: TRealFs;
  Cm, Dm: TCommander;
  MFs: TMemFs;
  I: LongInt;
begin
  Root := IncludeTrailingPathDelimiter(GetTempDir) + 'vy-view-test';
  ForceDirectories(Root + '/dir');
  WriteTextFile(Root + '/crlf.txt', #$CF#$C4#$C9#$CE'' + #13#10 + #$C4#$D7#$C1'' + #13#10 + #$D4#$D2#$C9'');
  WriteTextFile(Root + '/bin.dat', 'ab' + #0 + 'cd');
  WriteTextFile(Root + '/bad.txt', 'a' + #255 + 'b' + #9 + 'c' + #1 + #$A7'');
  WriteTextFile(Root + '/empty.txt', '');
  S := '';
  for I := 1 to 7500 do
    S := S + 'abcdefghi' + #10;
  WriteTextFile(Root + '/big.txt', S);
  S := '';
  for I := 1 to 30 do
    S := S + #$D2#$D1#$C4#$CF#$CB' ' + IntToStr(I) + #10;
  WriteTextFile(Root + '/thirty.txt', S);
  Fs := TRealFs.Create(Root);
  Cm := TCommander.Create(Fs);
  try
    Cm.GoTo_(0, '/');
    { курсор на файл за назвою }
    I := 0;
    while (I < Cm.Panel[0].Count) and (Cm.Panel[0].E[I].Name <> 'crlf.txt') do Inc(I);
    Cm.Panel[0].Cursor := I;
    Cm.Enter(0);
    Check(#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4': Enter '#$CE#$C1' '#$C6#$C1#$CA#$CC#$A6' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4', CRLF '#$D0#$D2#$C9#$C2#$D2#$C1#$CE#$CF'',
          Cm.Viewing and (Length(Cm.ViewLine) = 3) and (Cm.ViewLine[0] = #$CF#$C4#$C9#$CE'') and
          (Cm.ViewLine[2] = #$D4#$D2#$C9'') and (Cm.ViewNote = '') and (Cm.ViewTitle = 'crlf.txt'));
    Cm.KeyDown(kEsc, 0);
    Check(#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4': Esc '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$D0#$C1#$CE#$C5#$CC#$A6', '#$D0#$C5#$D2#$C5#$CC#$A6#$CB' '#$C3#$A6#$CC#$C9#$CA'', (not Cm.Viewing) and (Cm.Panel[0].Count = 7));
    I := 0;
    while Cm.Panel[0].E[I].Name <> 'dir' do Inc(I);
    Cm.Panel[0].Cursor := I;
    Cm.Enter(0);
    Check(#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4': Enter '#$CE#$C1' '#$CB#$C1#$D4#$C1#$CC#$CF#$DA#$A6', '#$D1#$CB' '#$A6' '#$D2#$C1#$CE#$A6#$DB#$C5', '#$DA#$C1#$C8#$CF#$C4#$C9#$D4#$D8' '#$D5' '#$CE#$D8#$CF#$C7#$CF'', (not Cm.Viewing) and (Cm.Panel[0].Path = '/dir'));
    Cm.Up(0);
    I := 0;
    while Cm.Panel[0].E[I].Name <> 'bin.dat' do Inc(I);
    Cm.Panel[0].Cursor := I;
    Cm.Enter(0);
    Check(#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4': '#$C4#$D7#$A6#$CA#$CB#$CF#$D7#$C9#$CA' '#$C6#$C1#$CA#$CC' '#$CE#$C5' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4#$D4#$D8#$D3#$D1', '#$A4' '#$D0#$D2#$C9#$CD#$A6#$D4#$CB#$C1'',
          Cm.Viewing and (Length(Cm.ViewLine) = 0) and (Pos(#$C4#$D7#$A6#$CA#$CB#$CF#$D7'', Cm.ViewNote) > 0));
    Cm.KeyDown(kBackspace, 0);
    I := 0;
    while Cm.Panel[0].E[I].Name <> 'bad.txt' do Inc(I);
    Cm.Panel[0].Cursor := I;
    Cm.Enter(0);
    Check(#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4': '#$C8#$C9#$C2#$CE#$C9#$CA' UTF-8 '#$D3#$D4#$C1#$A4' "?", '#$D4#$C1#$C2#$D5#$CC#$D1#$C3#$A6#$D1' '#$D0#$D2#$CF#$C2#$A6#$CC#$C1#$CD#$C9', '#$CB#$C5#$D2#$A6#$D7#$CE#$C9#$CA' "'#$9E'", '#$D0#$D2#$C1#$D7#$C9#$CC#$D8#$CE#$C1' "'#$A7'" '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1'',
          Cm.Viewing and (Length(Cm.ViewLine) = 1) and (Cm.ViewLine[0] = 'a?b    c'#$9E#$A7''));
    Cm.KeyDown(kEsc, 0);
    I := 0;
    while Cm.Panel[0].E[I].Name <> 'empty.txt' do Inc(I);
    Cm.Panel[0].Cursor := I;
    Cm.Enter(0);
    Check(#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4': '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$C6#$C1#$CA#$CC' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1' '#$C2#$C5#$DA' '#$D2#$D1#$C4#$CB#$A6#$D7'', Cm.Viewing and (Length(Cm.ViewLine) = 0));
    Cm.KeyDown(kEsc, 0);
    I := 0;
    while Cm.Panel[0].E[I].Name <> 'big.txt' do Inc(I);
    Cm.Panel[0].Cursor := I;
    Cm.Enter(0);
    Check(#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4': '#$D7#$C5#$CC#$C9#$CB#$C9#$CA' '#$C6#$C1#$CA#$CC' '#$CF#$C2#$D2#$A6#$DA#$C1#$A4#$D4#$D8#$D3#$D1' '#$C4#$CF' '#$CD#$C5#$D6#$A6' '#$D2#$D1#$C4#$CB#$A6#$D7' '#$A6' '#$CD#$C1#$A4' '#$D0#$D2#$C9#$CD#$A6#$D4#$CB#$D5'',
          Cm.Viewing and (Length(Cm.ViewLine) = ViewLines) and (Pos(#$D0#$CF#$DE#$C1#$D4#$CF#$CB'', Cm.ViewNote) > 0));
    Cm.KeyDown(kEsc, 0);
    I := 0;
    while Cm.Panel[0].E[I].Name <> 'thirty.txt' do Inc(I);
    Cm.Panel[0].Cursor := I;
    Cm.Enter(0);
    Cm.ViewRows := 10;
    Cm.KeyDown(kDown, 0);
    Check(#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4': '#$D3#$D4#$D2#$A6#$CC#$CB#$C1' '#$D7#$CE#$C9#$DA' '#$D0#$D2#$CF#$CB#$D2#$D5#$DE#$D5#$A4' '#$CE#$C1' '#$D2#$D1#$C4#$CF#$CB'', Cm.ViewTop = 1);
    Cm.KeyDown(kPgDn, 0);
    Check(#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4': PgDn '#$CE#$C1' '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$D5' '#$C2#$C5#$DA' '#$CF#$C4#$CE#$CF#$C7#$CF' '#$D2#$D1#$C4#$CB#$C1'', Cm.ViewTop = 10);
    Cm.KeyDown(kEnd, 0);
    Check(#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4': End '#$C4#$CF' '#$CB#$A6#$CE#$C3#$D1' (30 - 10 = 20), '#$C4#$C1#$CC#$A6' '#$CE#$C5' '#$A7#$C4#$C5'', Cm.ViewTop = 20);
    Cm.KeyDown(kDown, 0);
    Check(#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4': '#$CE#$C9#$D6#$DE#$C5' '#$CB#$A6#$CE#$C3#$D1' '#$CE#$C5' '#$D0#$D2#$CF#$CB#$D2#$D5#$DE#$D5#$A4#$D4#$D8#$D3#$D1'', Cm.ViewTop = 20);
    Cm.KeyDown(kHome, 0);
    Cm.KeyDown(kUp, 0);
    Check(#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4': Home '#$A6' '#$D7#$C7#$CF#$D2#$D5' '#$CE#$C5' '#$D7#$C9#$C8#$CF#$C4#$D1#$D4#$D8' '#$DA#$C1' '#$D0#$CF#$DE#$C1#$D4#$CF#$CB'', Cm.ViewTop = 0);
    Check(#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4': '#$D3#$D4#$CF#$D2#$CF#$CE#$CE#$A6' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$C0#$D4#$D8' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4' '#$A6' '#$CE#$C5' '#$C4#$A6#$C0#$D4#$D8' '#$CE#$C1' '#$D0#$C1#$CE#$C5#$CC#$A6'',
          (not Cm.KeyDown(kTab, 0)) and Cm.Viewing and (Cm.Active = 0));
    Cm.KeyDown(kEsc, 0);
    {$IFDEF UNIX}
    fpSymlink(PChar(Root + '/crlf.txt'), PChar(Root + '/lnk'));
    fpMkfifo(PChar(Root + '/pipe'), &600);
    Cm.GoTo_(0, '/');
    I := 0;
    while Cm.Panel[0].E[I].Name <> 'pipe' do Inc(I);
    Cm.Panel[0].Cursor := I;
    Cm.Enter(0);
    Check(#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4': '#$CB#$C1#$CE#$C1#$CC' (FIFO) '#$CE#$C5' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1' '#$CA' '#$CE#$C5' '#$DA#$C1#$D7#$C9#$D3#$C1#$A4'',
          Cm.Viewing and (Length(Cm.ViewLine) = 0) and (Pos(#$CE#$C5' '#$DA#$D7#$C9#$DE#$C1#$CA#$CE#$C9#$CA'', Cm.ViewNote) > 0));
    Cm.KeyDown(kEsc, 0);
    I := 0;
    while Cm.Panel[0].E[I].Name <> 'lnk' do Inc(I);
    Cm.Panel[0].Cursor := I;
    Cm.Enter(0);
    Check(#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4': '#$D3#$C9#$CD#$D7#$CF#$CC#$A6#$DE#$CE#$C5' '#$D0#$CF#$D3#$C9#$CC#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1'', Cm.Viewing and (Pos(#$CE#$C5' '#$DA#$D7#$C9#$DE#$C1#$CA#$CE#$C9#$CA'', Cm.ViewNote) > 0));
    Cm.KeyDown(kEsc, 0);
    Check(#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4': '#$DB#$CC#$D1#$C8' '#$A6#$DA' ".." '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1' '#$CE#$C1' '#$D2#$A6#$D7#$CE#$A6' '#$E6#$F3'', Fs.ReadHead('/../etc/passwd', 100, S) <> '');
    {$ENDIF}
  finally
    Cm.Free;
    Fs.Free;
    DeleteFile(Root + '/lnk');
    DeleteFile(Root + '/pipe');
    for S in ['crlf.txt', 'bin.dat', 'bad.txt', 'empty.txt', 'big.txt', 'thirty.txt'] do
      DeleteFile(Root + '/' + S);
    RemoveDir(Root + '/dir');
    RemoveDir(Root);
  end;
  MFs := TMemFs.Create;
  MFs.AddFile('/a.txt', 10);
  Dm := TCommander.Create(MFs);
  try
    Dm.GoTo_(0, '/');
    Dm.Panel[0].Cursor := 0;
    Dm.Enter(0);
    Check(#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4': '#$D5' '#$C4#$C5#$CD#$CF'-'#$C6#$C1#$CA#$CC#$C1#$C8' '#$D5' '#$D0#$C1#$CD''''#$D1#$D4#$A6' '#$D4#$C5#$D6' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1'', Dm.Viewing and (Length(Dm.ViewLine) = 3));
  finally
    Dm.Free;
    MFs.Free;
  end;
end;

procedure DashboardSelfTest;
var
  Wm: TWm;
  Dmg: TRegion;
  Reg: TCmdRegistry;
  N: LongInt;
  Ok: Boolean;
begin
  Check(#$DD#$C9#$D4#$CF#$CB': '#$DE#$C1#$D3' '#$D2#$CF#$C2#$CF#$D4#$C9' '#$D3#$CC#$CF#$D7#$C1#$CD#$C9'',
        (FormatUptime(7) = '7 '#$D3'') and (FormatUptime(252) = '4 '#$C8#$D7' 12 '#$D3'') and
        (FormatUptime(11100) = '3 '#$C7#$CF#$C4' 5 '#$C8#$D7'') and (FormatUptime(-5) = '0 '#$D3''));
  Check(#$DD#$C9#$D4#$CF#$CB': '#$D0''''#$D1#$D4#$C1' '#$A6#$CB#$CF#$CE#$CB#$C1' '#$CD#$C1#$A4' '#$CE#$C1#$DA#$D7#$D5' '#$CA' '#$CD#$C1#$CC#$C0#$CE#$CF#$CB'', (IconName(IconDashboard) = #$FD#$C9#$D4#$CF#$CB'') and (IconInkCount(IconDashboard) > 100));
  RegInit(Reg);
  RegisterStandard(Reg);
  WmInit(Wm, 480, 270);
  SetLength(Dmg, 0);
  WmDashOpen(Wm, Dmg);
  Check(#$DD#$C9#$D4#$CF#$CB': '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1', '#$D5' '#$D3#$D0#$C9#$D3#$CB#$D5' '#$C4#$C5#$D7''''#$D1#$D4#$D8' '#$D2#$D1#$C4#$CB#$A6#$D7'', (Wm.DashId <> 0) and (Wm.DashDlg.Ctl[1].ItemCount = 9));
  Check(#$DD#$C9#$D4#$CF#$CB': '#$D0#$C5#$D2#$DB#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$D0#$D2#$CF' '#$DE#$C1#$D3' '#$D2#$CF#$C2#$CF#$D4#$C9', '#$D4#$D2#$C5#$D4#$A6#$CA' '#$D0#$D2#$CF' '#$C5#$CB#$D2#$C1#$CE'',
        (Pos(#$F0#$D2#$C1#$C3#$C0#$A4': ', string(Wm.DashDlg.Ctl[1].Items[0])) = 1) and
        (Pos('480x270', string(Wm.DashDlg.Ctl[1].Items[2])) > 0));
  Ok := True;
  for N := 0 to Wm.DashDlg.Ctl[1].ItemCount - 1 do
    if Length(Wm.DashDlg.Ctl[1].Items[N]) >= 44 then Ok := False;   { довг╕ рядки обр╕зало б посеред л╕тери }
  Check(#$DD#$C9#$D4#$CF#$CB': '#$D6#$CF#$C4#$C5#$CE' '#$D2#$D1#$C4#$CF#$CB' '#$CE#$C5' '#$D7#$D0#$C9#$D2#$C1#$A4#$D4#$D8#$D3#$D1' '#$D7' '#$CD#$C5#$D6#$D5' '#$C4#$CF#$D7#$D6#$C9#$CE#$C9'', Ok);
  N := Wm.Count;
  WmDashOpen(Wm, Dmg);
  Check(#$DD#$C9#$D4#$CF#$CB': '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1' '#$D0#$A6#$C4#$CE#$A6#$CD#$C1#$A4' '#$CE#$C1#$D1#$D7#$CE#$C5' '#$D7#$A6#$CB#$CE#$CF'', Wm.Count = N);
  Wm.DashDlg.Result := 1;
  WmDashTake(Wm, Dmg);
  Check(#$DD#$C9#$D4#$CF#$CB': "'#$EF#$CE#$CF#$D7#$C9#$D4#$C9'" '#$D0#$C5#$D2#$C5#$DE#$C9#$D4#$D5#$A4' '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$D5' '#$CA' '#$CC#$C9#$DB#$C1#$A4' '#$CF#$C4#$CE#$C5' '#$D7#$A6#$CB#$CE#$CF'', (Wm.DashId <> 0) and (Wm.Count = N));
  Wm.DashDlg.Result := 2;
  WmDashTake(Wm, Dmg);
  Check(#$DD#$C9#$D4#$CF#$CB': "'#$FA#$C1#$CB#$D2#$C9#$D4#$C9'" '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$D7#$A6#$CB#$CE#$CF'', (Wm.DashId = 0) and (Wm.Count = N - 1));
  Wm.IconsShown := True;
  Wm.IconX[IconDashboard] := 100;
  Wm.IconY[IconDashboard] := 100;
  SetLength(Dmg, 0);
  CoreHandle(Wm, Reg, MakeMouse(evMouseDouble, 110, 110), Dmg);
  Check(#$DD#$C9#$D4#$CF#$CB': '#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C9#$CA' '#$CB#$CC#$A6#$CB' '#$D0#$CF' '#$A6#$CB#$CF#$CE#$C3#$A6' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$D7#$A6#$CB#$CE#$CF'', Wm.DashId <> 0);
end;

procedure IconDragSelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  X0, Y0, I, J: LongInt;
  R, R2: TRect;
  Ok: Boolean;
  Pf, Pf2: TPrefs;

  procedure Send(Kind, PX, PY: LongInt);
  begin
    SetLength(Dmg, 0);
    CoreHandle(Wm, Reg, MakeMouse(Kind, PX, PY), Dmg);
    if Length(Dmg) > 0 then
      WmPaint(Wm, F, Dmg);
  end;

begin
  RegInit(Reg);
  RegisterStandard(Reg);
  WmInit(Wm, 480, 270);
  Wm.IconsShown := True;
  FrameInit(F, 480, 270);
  FrameInit(G, 480, 270);
  WmPaintAll(Wm, F);
  R := WmIconRect(Wm, 0);
  X0 := R.L + 40;
  Y0 := R.T + 12;
  Send(evMouseDown, X0, Y0);
  Send(evMouseMove, X0 + 2, Y0 + 1);
  Send(evMouseUp, X0 + 2, Y0 + 1);
  R2 := WmIconRect(Wm, 0);
  Check(#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CE#$D1' '#$A6#$CB#$CF#$CE#$CF#$CB': '#$C4#$D2#$A6#$C2#$CE#$C5' '#$D4#$D2#$C5#$CD#$D4#$A6#$CE#$CE#$D1' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$CB#$CC#$A6#$CB#$CF#$CD', '#$A6#$CB#$CF#$CE#$CB#$C1' '#$CE#$C5' '#$DA#$D3#$D5#$CE#$D5#$CC#$C1#$D3#$D8'',
        (R2.L = R.L) and (R2.T = R.T) and (Wm.IconSel = 0));
  Send(evMouseDown, X0, Y0);
  Send(evMouseMove, X0 - 200, Y0 + 60);
  R2 := WmIconRect(Wm, 0);
  Check(#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CE#$D1' '#$A6#$CB#$CF#$CE#$CF#$CB': '#$A6#$CB#$CF#$CE#$CB#$C1' '#$A7#$C4#$C5' '#$DA#$C1' '#$D7#$CB#$C1#$DA#$A6#$D7#$CE#$C9#$CB#$CF#$CD'', (R2.L = R.L - 200) and (R2.T = R.T + 60));
  Send(evMouseUp, X0 - 200, Y0 + 60);
  R2 := WmIconRect(Wm, 0);
  Check(#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CE#$D1' '#$A6#$CB#$CF#$CE#$CF#$CB': '#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4#$D0#$D5#$D3#$CB#$C1#$CE#$CE#$D1' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$D4#$C1#$CD', '#$C4#$C5' '#$D7#$A6#$CC#$D8#$CE#$CF'',
        (R2.L = R.L - 200) and (R2.T = R.T + 60));
  WmPaintAll(Wm, G);
  Check(#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CE#$D1' '#$A6#$CB#$CF#$CE#$CF#$CB': '#$DE#$C1#$D3#$D4#$CB#$CF#$D7#$C5' '#$CA' '#$D0#$CF#$D7#$CE#$C5' '#$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1' '#$DA#$C2#$A6#$C7#$C1#$C0#$D4#$D8#$D3#$D1'', SameFrames(F, G));
  Check(#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CE#$D1' '#$A6#$CB#$CF#$CE#$CF#$CB': '#$D3#$D4#$A6#$CC' '#$CE#$C5' '#$DA#$D3#$D5#$CE#$D5#$D7#$D3#$D1'', (Wm.ViewX = 0) and (Wm.ViewY = 0) and (not Wm.Panning));
  { кида╓мо ╕конку 2 просто на ╕конку 1: вона ма╓ стати на найближче в╕льне м╕сце }
  R := WmIconRect(Wm, 1);
  Send(evMouseDown, WmIconRect(Wm, 2).L + 40, WmIconRect(Wm, 2).T + 12);
  X0 := R.L + 40;
  Y0 := R.T + 12;
  Send(evMouseMove, X0, Y0);
  Send(evMouseUp, X0, Y0);
  Ok := True;
  for I := 0 to IconCount - 1 do
    for J := I + 1 to IconCount - 1 do
      if (WmIconRect(Wm, I).L < WmIconRect(Wm, J).R) and (WmIconRect(Wm, J).L < WmIconRect(Wm, I).R) and
         (WmIconRect(Wm, I).T < WmIconRect(Wm, J).B) and (WmIconRect(Wm, J).T < WmIconRect(Wm, I).B) then
        Ok := False;
  Check(#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CE#$D1' '#$A6#$CB#$CF#$CE#$CF#$CB': '#$CB#$C9#$CE#$D5#$D4#$C1' '#$CE#$C1' '#$DA#$C1#$CA#$CE#$D1#$D4#$C5' '#$CD#$A6#$D3#$C3#$C5' '#$D3#$D4#$C1#$A4' '#$D0#$CF#$D2#$D5#$DE', '#$A6#$CB#$CF#$CE#$CB#$C9' '#$CE#$C5' '#$CE#$C1#$CC#$D1#$C7#$C1#$C0#$D4#$D8'', Ok);
  R2 := WmIconRect(Wm, 2);
  Check(#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CE#$D1' '#$A6#$CB#$CF#$CE#$CF#$CB': '#$D7#$CF#$CE#$C1' '#$CC#$C9#$DB#$C9#$CC#$C1#$D3#$D8' '#$C2#$A6#$CC#$D1' '#$CD#$A6#$D3#$C3#$D1' '#$D7#$A6#$C4#$D0#$D5#$D3#$CB#$C1#$CE#$CE#$D1'',
        (Abs(R2.L - R.L) <= 100) and (Abs(R2.T - R.T) <= 60) and (R2.T >= MenuBarH));
  WmPaintAll(Wm, G);
  Check(#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CE#$D1' '#$A6#$CB#$CF#$CE#$CF#$CB': '#$D0#$A6#$D3#$CC#$D1' '#$CB#$C9#$C4#$C1#$CE#$CE#$D1' '#$CE#$C1' '#$DA#$C1#$CA#$CE#$D1#$D4#$C5' '#$DE#$C1#$D3#$D4#$CB#$CF#$D7#$C5' '#$CA' '#$D0#$CF#$D7#$CE#$C5' '#$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1' '#$DA#$C2#$A6#$C7#$C1#$C0#$D4#$D8#$D3#$D1'',
        SameFrames(F, G));
  Send(evMouseDown, WmIconRect(Wm, 0).L + 40, WmIconRect(Wm, 0).T + 12);
  Send(evMouseMove, 5000, 5000);
  R2 := WmIconRect(Wm, 0);
  Send(evMouseUp, 5000, 5000);
  Check(#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CE#$D1' '#$A6#$CB#$CF#$CE#$CF#$CB': '#$DA#$C1' '#$CD#$C5#$D6#$A6' '#$C5#$CB#$D2#$C1#$CE#$C1' '#$CE#$C5' '#$D7#$C9#$C8#$CF#$C4#$C9#$D4#$D8'',
        (R2.R <= 480) and (R2.B <= 270) and (R2.L >= 0) and (R2.T >= MenuBarH));
  { збереження }
  Check(#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CE#$D1' '#$A6#$CB#$CF#$CE#$CF#$CB': '#$D0#$C5#$D2#$C5#$D3#$D4#$C1#$CE#$CF#$D7#$CB#$D5' '#$D0#$CF#$DA#$CE#$C1#$DE#$C5#$CE#$CF' '#$C4#$CC#$D1' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CE#$D1'', Wm.IconsDirty);
  WmIconsStore(Wm);
  PrefsCollect(Pf);
  Pf2 := Pf;
  Check(#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CE#$D1' '#$A6#$CB#$CF#$CE#$CF#$CB': '#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1' '#$DA#$C1#$D0#$C9#$D3#$D5#$C0#$D4#$D8' '#$A6' '#$DE#$C9#$D4#$C1#$C0#$D4#$D8' '#$CD#$A6#$D3#$C3#$C5'', 
        (SettingsParse(SettingsSerialize(Pf), Pf2) = '') and (Pf2.IconX[0] = Pf.IconX[0]) and
        (Pf2.IconY[3] = Pf.IconY[3]) and (Pf.IconX[0] >= 0));
  Check(#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CE#$D1' '#$A6#$CB#$CF#$CE#$CF#$CB': '#$C8#$C9#$C2#$CE#$C9#$CA' '#$CE#$CF#$CD#$C5#$D2' '#$DE#$C9' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$C0#$D4#$D8#$D3#$D1'',
        (SettingsParse('icon.9.x=5', Pf2) <> '') and (SettingsParse('icon.0.x=-3', Pf2) <> '') and
        (SettingsParse('icon.0.x=abc', Pf2) <> ''));
  IconSavedX[1] := 5000;
  IconSavedY[1] := 5000;
  WmInit(Wm, 480, 270);
  WmIconsRestore(Wm);
  R2 := WmIconRect(Wm, 1);
  Check(#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CE#$D1' '#$A6#$CB#$CF#$CE#$CF#$CB': '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$C5' '#$CD#$A6#$D3#$C3#$C5' '#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' '#$C5#$CB#$D2#$C1#$CE#$C1' '#$D7#$D4#$C9#$D3#$CB#$C1#$A4#$D4#$D8#$D3#$D1' '#$D7' '#$C5#$CB#$D2#$C1#$CE'',
        (R2.R <= 480) and (R2.B <= 270) and (R2.T >= MenuBarH));
  IconSavedX[1] := -1;
  IconSavedY[1] := -1;
  WmInit(Wm, 480, 270);
  WmIconsRestore(Wm);
  for I := 0 to IconCount - 1 do
  begin
    IconSavedX[I] := -1;
    IconSavedY[I] := -1;
  end;
  Check(#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CE#$D1' '#$A6#$CB#$CF#$CE#$CF#$CB': '#$C2#$C5#$DA' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF#$C7#$CF' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$D0#$CF#$DE#$C1#$D4#$CB#$CF#$D7#$C5' '#$CD#$A6#$D3#$C3#$C5'',
        (Wm.IconX[1] = 480 - 84 - 4) and (Wm.IconY[1] = MenuBarH + 8 + 48));
end;

procedure IconSelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  I, X, Y, N, Cnt: LongInt;
  R, R2: TRect;
  Ok: Boolean;
  OldStyle, FlatInk, DitherInk: LongInt;

  procedure Send(Kind, PX, PY: LongInt);
  begin
    SetLength(Dmg, 0);
    CoreHandle(Wm, Reg, MakeMouse(Kind, PX, PY), Dmg);
    if Length(Dmg) > 0 then
      WmPaint(Wm, F, Dmg);
  end;

  function CenterX(K: LongInt): LongInt;
  begin
    Result := (WmIconRect(Wm, K).L + WmIconRect(Wm, K).R) div 2;
  end;

  function CenterY(K: LongInt): LongInt;
  begin
    Result := WmIconRect(Wm, K).T + 12;
  end;

  function BlackPixels(const Frame: TFrame): LongInt;
  var
    PX, PY: LongInt;
  begin
    Result := 0;
    for PY := 0 to FrameH(Frame) - 1 do
      for PX := 0 to FrameW(Frame) - 1 do
        if FrameGet(Frame, PX, PY) then
          Inc(Result);
  end;

begin
  OldStyle := IconStyle;
  Ok := True;
  for I := 0 to IconCount - 1 do
    if (IconInkCount(I) < 100) or (IconName(I) = '') then Ok := False;
  Check(#$A6#$CB#$CF#$CE#$CB#$C9': '#$CB#$CF#$D6#$CE#$C1' '#$CD#$C1#$A4' '#$CE#$C1#$DA#$D7#$D5' '#$CA' '#$CD#$C1#$CC#$C0#$CE#$CF#$CB'', Ok and (IconName(IconCount) = ''));

  { Обидва набори мають реально малюватися, а не лише перемикатися в налаштуваннях. }
  Ok := True;
  for I := 0 to IconCount - 1 do
  begin
    if not IconStyleApply(0) then
      Ok := False;
    FrameInit(F, IconSize, IconSize);
    DrawIcon(F, 0, 0, I, False);
    FlatInk := BlackPixels(F);

    if not IconStyleApply(1) then
      Ok := False;
    FrameInit(G, IconSize, IconSize);
    DrawIcon(G, 0, 0, I, False);
    DitherInk := BlackPixels(G);

    if (FlatInk = 0) or (DitherInk = 0) then
      Ok := False;
    if (I = IconSettings) or (I = IconSeed) or (I = IconCherry) then
    begin
      if SameFrames(F, G) then
        Ok := False;
    end
    else if not SameFrames(F, G) then
      Ok := False;
  end;
  Check(#$A6#$CB#$CF#$CE#$CB#$C9': '#$DA#$CD#$A6#$DB#$C1#$CE#$C9#$CA' '#$CE#$C1#$C2#$A6#$D2' '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4' '#$D0#$CC#$CF#$D3#$CB#$A6' '#$DA#$CE#$C1#$DE#$CB#$C9' '#$CA' '#$DA#$C1#$D4#$A6#$CE#$C0#$A4' '#$CF#$C2''''#$A4#$CD#$CE#$A6'', Ok);
  Check(#$A6#$CB#$CF#$CE#$CB#$C9': '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$D3#$D4#$C9#$CC#$D8' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1' '#$C2#$C5#$DA' '#$DA#$CD#$A6#$CE#$C9' '#$C1#$CB#$D4#$C9#$D7#$CE#$CF#$C7#$CF'',
    (not IconStyleApply(-1)) and (IconStyle = 1) and
    (not IconStyleApply(IconStyleCount)) and (IconStyle = 1));

  FrameInit(F, IconSize, IconSize);
  DrawIcon(F, 0, 0, IconCommander, False);
  FrameInit(G, IconSize, IconSize);
  DrawIcon(G, 0, 0, IconCommander, True);
  Check(#$A6#$CB#$CF#$CE#$CB#$C9': '#$A6#$CE#$D7#$C5#$D2#$D3#$A6#$D1' '#$CD#$A6#$CE#$D1#$A4' '#$DE#$CF#$D2#$CE#$CF'-'#$C2#$A6#$CC#$A6' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6'', not SameFrames(F, G));

  { Проб╕л у спрайт╕ прозорий: в╕н не затира╓ вже намальований ст╕л. }
  FrameInit(F, IconSize + 2, IconSize + 2);
  for Y := 0 to FrameH(F) - 1 do
    for X := 0 to FrameW(F) - 1 do
      FrameSet(F, X, Y, True);
  DrawIcon(F, 1, 1, IconCommander, False);
  Check(#$A6#$CB#$CF#$CE#$CB#$C9': '#$D0#$D2#$CF#$DA#$CF#$D2#$C9#$CA' '#$CB#$D5#$D4' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$C6#$CF#$CE' '#$D0#$A6#$C4' '#$DA#$CE#$C1#$DE#$CB#$CF#$CD'', FrameGet(F, 1, 1));
  FrameClone(F, G);
  DrawIcon(F, 1, 1, -1, False);
  Check(#$A6#$CB#$CF#$CE#$CB#$C9': '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$CE#$CF#$CD#$C5#$D2' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$CB#$C1#$C4#$D2'', SameFrames(F, G));
  Check(#$A6#$CB#$CF#$CE#$CB#$C9': '#$D0#$CF#$D0#$C5#$D2#$C5#$C4#$CE#$A6#$CA' '#$D3#$D4#$C9#$CC#$D8' '#$D7#$A6#$C4#$CE#$CF#$D7#$CC#$C5#$CE#$CF' '#$D0#$A6#$D3#$CC#$D1' '#$D4#$C5#$D3#$D4#$D5'', IconStyleApply(OldStyle));

  RegInit(Reg);
  RegisterStandard(Reg);
  WmInit(Wm, 480, 270);
  FrameInit(F, 480, 270);
  FrameInit(G, 480, 270);
  Check(#$A6#$CB#$CF#$CE#$CB#$C9': '#$D5' '#$C7#$CF#$CC#$A6#$CA' '#$D3#$C3#$C5#$CE#$A6' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$A6', '#$D0#$A6#$C4' '#$CE#$C9#$CD#$C9' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$CC#$CF#$D7#$C9#$D4#$D8#$D3#$D1'',
        (not Wm.IconsShown) and (WmIconAt(Wm, 440, 30) = -1));
  WmPaintAll(Wm, F);
  Wm.IconsShown := True;
  WmPaintAll(Wm, G);
  Check(#$A6#$CB#$CF#$CE#$CB#$C9': '#$D0#$CF#$CB#$C1#$DA#$C1#$CE#$A6' '#$DA#$CD#$A6#$CE#$C0#$C0#$D4#$D8' '#$CD#$C1#$CC#$C0#$CE#$CF#$CB' '#$D3#$D4#$CF#$CC#$C1'', not SameFrames(F, G));
  Ok := True;
  for I := 0 to IconCount - 1 do
  begin
    R := WmIconRect(Wm, I);
    if (R.L < 0) or (R.R > Wm.ScreenW) or (R.T < MenuBarH) or (R.B > Wm.ScreenH - DockH) then Ok := False;
    for N := 0 to I - 1 do
    begin
      R2 := WmIconRect(Wm, N);
      if (R.L < R2.R) and (R2.L < R.R) and (R.T < R2.B) and (R2.T < R.B) then Ok := False;
    end;
  end;
  Check(#$A6#$CB#$CF#$CE#$CB#$C9': '#$D5#$D3#$A6' '#$D7#$CD#$A6#$DD#$C1#$C0#$D4#$D8#$D3#$D1' '#$CE#$C1' '#$C5#$CB#$D2#$C1#$CE' 480x270 '#$CD#$A6#$D6' '#$D3#$D4#$D2#$A6#$DE#$CB#$CF#$C0' '#$CA' '#$C4#$CF#$CB#$CF#$CD' '#$CA' '#$CE#$C5' '#$CE#$C1#$CC#$D1#$C7#$C1#$C0#$D4#$D8'', Ok);
  Check(#$A6#$CB#$CF#$CE#$CB#$C9': '#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$C1' '#$D0#$A6#$C4' '#$D4#$CF#$DE#$CB#$CF#$C0' '#$C4#$C1#$A4' '#$CE#$CF#$CD#$C5#$D2', '#$D0#$CF#$D2#$CF#$D6#$CE#$A4' '#$CD#$A6#$D3#$C3#$C5' '#$C4#$C1#$A4' -1',
        (WmIconAt(Wm, CenterX(0), CenterY(0)) = 0) and (WmIconAt(Wm, CenterX(3), CenterY(3)) = 3) and
        (WmIconAt(Wm, 20, 100) = -1) and (WmIconAt(Wm, CenterX(0), 5) = -1));
  WmPaintAll(Wm, F);
  Send(evMouseDown, CenterX(1), CenterY(1));
  Check(#$A6#$CB#$CF#$CE#$CB#$C9': '#$CB#$CC#$A6#$CB' '#$D7#$C9#$C4#$A6#$CC#$D1#$A4' '#$A6#$CB#$CF#$CE#$CB#$D5' '#$CA' '#$CE#$C5' '#$D0#$CF#$DE#$C9#$CE#$C1#$A4' '#$DA#$D3#$D5#$D7' '#$D3#$D4#$CF#$CC#$D5'', (Wm.IconSel = 1) and (not Wm.Panning));
  Send(evMouseUp, CenterX(1), CenterY(1));
  WmPaintAll(Wm, G);
  Check(#$A6#$CB#$CF#$CE#$CB#$C9': '#$D7#$C9#$C2#$A6#$D2' '#$D0#$C5#$D2#$C5#$CD#$C1#$CC#$D8#$CF#$D7#$C1#$CE#$CF' '#$DA' '#$D0#$CF#$DB#$CB#$CF#$C4#$D6#$C5#$CE#$CF#$A7' '#$CF#$C2#$CC#$C1#$D3#$D4#$A6' '#$D4#$C1#$CB', '#$D1#$CB' '#$D0#$CF#$D7#$CE#$C5' '#$D0#$C5#$D2#$C5#$CD#$C1#$CC#$D8#$CF#$D7#$D5#$D7#$C1#$CE#$CE#$D1'', SameFrames(F, G));
  Send(evMouseDown, 20, 100);
  Check(#$A6#$CB#$CF#$CE#$CB#$C9': '#$CB#$CC#$A6#$CB' '#$D0#$CF' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$CD#$D5' '#$DA#$CE#$A6#$CD#$C1#$A4' '#$D7#$C9#$C2#$A6#$D2' '#$A6' '#$D4#$D1#$C7#$CE#$C5' '#$D3#$D4#$A6#$CC'', (Wm.IconSel = -1) and Wm.Panning);
  Send(evMouseUp, 20, 100);
  WmPaintAll(Wm, G);
  Check(#$A6#$CB#$CF#$CE#$CB#$C9': '#$D0#$A6#$D3#$CC#$D1' '#$DA#$CE#$D1#$D4#$D4#$D1' '#$D7#$C9#$C2#$CF#$D2#$D5' '#$DE#$C1#$D3#$D4#$CB#$CF#$D7#$C5' '#$CA' '#$D0#$CF#$D7#$CE#$C5' '#$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1' '#$DA#$C2#$A6#$C7#$C1#$C0#$D4#$D8#$D3#$D1'', SameFrames(F, G));
  { зсув разом з╕ столом }
  R := WmIconRect(Wm, 0);
  SetLength(Dmg, 0);
  WmPan(Wm, 7, -5, Dmg);
  R2 := WmIconRect(Wm, 0);
  Check(#$A6#$CB#$CF#$CE#$CB#$C9': '#$A7#$C4#$D5#$D4#$D8' '#$D2#$C1#$DA#$CF#$CD' '#$DA#$A6' '#$D3#$D4#$CF#$CC#$CF#$CD'', (R2.L = R.L + 7) and (R2.T = R.T - 5));
  WmPanHome(Wm, Dmg);
  R2 := WmIconRect(Wm, 0);
  Check(#$A6#$CB#$CF#$CE#$CB#$C9': "'#$F3#$D4#$A6#$CC' '#$CE#$C1' '#$CD#$A6#$D3#$C3#$C5'" '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$A7#$C8'', (R2.L = R.L) and (R2.T = R.T));
  { в╕кно над ╕конкою перекрива╓ ╖╖ }
  DlgInit(IconDlg);
  R := WmIconRect(Wm, 2);
  SetLength(Dmg, 0);
  Cnt := Wm.Count;
  if WmAddDialog(Wm, R.L, R.T, 60, 40, @IconDlg, 'x', 0) then
    Check(#$A6#$CB#$CF#$CE#$CB#$C9': '#$D7#$A6#$CB#$CE#$CF' '#$DA#$D7#$C5#$D2#$C8#$D5' '#$D0#$C5#$D2#$C5#$CB#$D2#$C9#$D7#$C1#$A4' '#$A6#$CB#$CF#$CE#$CB#$D5', '#$CB#$CC#$A6#$CB' '#$D5' '#$CE#$D8#$CF#$C7#$CF' '#$CE#$C5' '#$D7#$C9#$C4#$A6#$CC#$D1#$A4' '#$A7#$A7'',
          (WmIconAt(Wm, CenterX(2), CenterY(2)) = -1) and (Wm.Count = Cnt + 1))
  else
    Check(#$A6#$CB#$CF#$CE#$CB#$C9': '#$D7#$A6#$CB#$CE#$CF' '#$DA#$D7#$C5#$D2#$C8#$D5' ('#$C4#$A6#$C1#$CC#$CF#$C7' '#$CE#$C5' '#$C4#$CF#$C4#$C1#$CE#$CF')', False);
  WmCloseTop(Wm, Dmg);
  { подв╕йний кл╕к в╕дкрива╓ програму }
  Cnt := Wm.Count;
  Send(evMouseDouble, CenterX(1), CenterY(1));
  Check(#$A6#$CB#$CF#$CE#$CB#$C9': '#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C9#$CA' '#$CB#$CC#$A6#$CB' '#$D0#$CF' "'#$EE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1#$C8'" '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$A7#$C8'', Wm.SetId <> 0);
  Send(evMouseDouble, CenterX(3), CenterY(3));
  Check(#$A6#$CB#$CF#$CE#$CB#$C9': '#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C9#$CA' '#$CB#$CC#$A6#$CB' '#$D0#$CF' "'#$FA#$C5#$D2#$CE#$D5'" '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$D5'', Wm.SeedId <> 0);
  N := Wm.Count;
  Send(evMouseDouble, CenterX(0), CenterY(0));
  Check(#$A6#$CB#$CF#$CE#$CB#$C9': '#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C9#$CA' '#$CB#$CC#$A6#$CB' '#$D0#$CF' "'#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2#$D5'" '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$D7#$A6#$CB#$CE#$CF'', Wm.Count > N);
  N := Wm.Count;
  Send(evMouseDouble, CenterX(2), CenterY(2));
  Check(#$A6#$CB#$CF#$CE#$CB#$C9': '#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C9#$CA' '#$CB#$CC#$A6#$CB' '#$D0#$CF' "'#$E4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2#$D5'" '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$D7#$A6#$CB#$CE#$CF'', Wm.Count > N);
end;

{ В╕кно "Увага" (Ctrl+Alt+Del): в╕дкриття, безпечне значення за замовчуванням, д╕╖, повторне в╕дкриття. }
procedure AttentionSelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  N0, N1, Key, Mods: LongInt;

  procedure Press(K, M: LongInt);
  begin
    SetLength(Dmg, 0);
    CoreHandle(Wm, Reg, MakeKey(K, M), Dmg);
    if Length(Dmg) > 0 then
      WmPaint(Wm, F, Dmg);
  end;

begin
  Check('ctrl+alt+del '#$D2#$CF#$DA#$C2#$C9#$D2#$C1#$A4#$D4#$D8#$D3#$D1'', ParseBinding('ctrl+alt+del', Key, Mods) and (Key = kDel) and
        (Mods = modCtrl or modAlt));
  BuildShowcase(Wm, F);
  FrameInitScaled(G, ShowcaseWidth, ShowcaseHeight, 1);
  RegInit(Reg);
  RegisterStandard(Reg);
  N0 := Wm.Count;
  Press(kDel, modCtrl or modAlt);
  Check(#$D5#$D7#$C1#$C7#$C1': '#$D7#$A6#$CB#$CE#$CF' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$CF' '#$D0#$CF#$D7#$C5#$D2#$C8' '#$D5#$D3#$A6#$C8'', (Wm.Count = N0 + 1) and (Wm.Win[Wm.Count - 1].Kind = 7) and
        (Wm.Win[Wm.Count - 1].Title = #$F5#$D7#$C1#$C7#$C1''));
  WmPaintAll(Wm, G);
  Check(#$D5#$D7#$C1#$C7#$C1': '#$DE#$C1#$D3#$D4#$CB#$CF#$D7#$C5' '#$D0#$C5#$D2#$C5#$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D0#$CF#$D7#$CE#$C9#$CD'', SameFrames(F, G));
  Press(kDel, modCtrl or modAlt);
  Check(#$D5#$D7#$C1#$C7#$C1': '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1' '#$CE#$C5' '#$C4#$D5#$C2#$CC#$C0#$A4' '#$D7#$A6#$CB#$CE#$CF'', Wm.Count = N0 + 1);
  Press(kEnter, 0);
  Check(#$D5#$D7#$C1#$C7#$C1': Enter '#$DA#$C1' '#$DA#$C1#$CD#$CF#$D7#$DE#$D5#$D7#$C1#$CE#$CE#$D1#$CD' '#$CC#$C9#$DB#$C5' '#$D3#$CB#$C1#$D3#$CF#$D7#$D5#$A4'', (Wm.Count = N0) and (not Wm.QuitRequested));
  Press(kDel, modCtrl or modAlt);
  Press(kEsc, 0);
  Check(#$D5#$D7#$C1#$C7#$C1': Esc '#$D3#$CB#$C1#$D3#$CF#$D7#$D5#$A4'', (Wm.Count = N0) and (not Wm.QuitRequested));
  { в╕кно "Екран" (ADR 0018) }
  Check(#$C5#$CB#$D2#$C1#$CE': '#$D0#$CF#$CC#$CF#$D4#$CE#$CF' 960x540 '#$CE#$C1' 1920x1080 '#$C4#$C1#$A4' x2, 480x270 '#$C4#$C1#$A4' x4, 1920x1080 '#$C4#$C1#$A4' x1',
        (ScreenFitScale(1, 1920, 1080) = 2) and (ScreenFitScale(0, 1920, 1080) = 4) and (ScreenFitScale(2, 1920, 1080) = 1));
  Check(#$C5#$CB#$D2#$C1#$CE': '#$DD#$CF' '#$CE#$C5' '#$D7#$CD#$A6#$DD#$D5#$A4#$D4#$D8#$D3#$D1', '#$C4#$C1#$A4' 0; '#$CE#$C1' 1280x720 '#$D3#$D4#$C1#$CE#$C4#$C1#$D2#$D4' '#$C4#$C1#$A4' x1',
        (ScreenFitScale(2, 1280, 720) = 0) and (ScreenFitScale(1, 800, 600) = 0) and (ScreenFitScale(1, 1280, 720) = 1));
  ScreenCfg.Canvas := 1; ScreenCfg.ScaleSel := ScaleAuto;
  Check(#$C5#$CB#$D2#$C1#$CE': "'#$E1#$D7#$D4#$CF'" '#$C2#$C5#$D2#$C5' '#$CE#$C1#$CA#$C2#$A6#$CC#$D8#$DB#$C9#$CA' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2'', ScreenEffectiveScale(ScreenCfg, 1920, 1080) = 2);
  ScreenCfg.ScaleSel := 4;
  Check(#$C5#$CB#$D2#$C1#$CE': '#$D0#$D2#$C9#$CD#$D5#$D3#$CF#$D7#$C9#$CA' x4 '#$D4#$C1#$CD', '#$C4#$C5' '#$D7#$CD#$A6#$DD#$D5#$A4#$D4#$D8#$D3#$D1' '#$CC#$C9#$DB#$C5' x2, '#$C4#$C1#$A4' x2', ScreenEffectiveScale(ScreenCfg, 1920, 1080) = 2);
  ScreenCfg.ScaleSel := 1;
  Check(#$C5#$CB#$D2#$C1#$CE': '#$D0#$D2#$C9#$CD#$D5#$D3#$CF#$D7#$C9#$CA' x1 '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' x1', ScreenEffectiveScale(ScreenCfg, 1920, 1080) = 1);
  ScreenCfgDefault(ScreenCfg);
  Check(#$C5#$CB#$D2#$C1#$CE': '#$D4#$C9#$D0#$CF#$D7#$C5' '#$D0#$CF#$CC#$CF#$D4#$CE#$CF' '#$DA#$C2#$A6#$D2#$CB#$C9' 960x540 ('#$D3#$D4#$C1#$CE#$C4#$C1#$D2#$D4')', (ScreenCfg.Canvas = 1) and (ScreenCfg.ScaleSel = ScaleAuto));
  SetLength(Dmg, 0);
  WmScreenOpen(Wm, Dmg);
  Check(#$C5#$CB#$D2#$C1#$CE': '#$D7#$A6#$CB#$CE#$CF' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$CF', '#$D0#$CF#$D4#$CF#$DE#$CE#$C9#$CA' '#$D7#$C9#$C2#$A6#$D2' '#$D5' '#$D3#$D0#$C9#$D3#$CB#$C1#$C8'',
        (Wm.Count = N0 + 1) and (Wm.Win[Wm.Count - 1].Title = #$E5#$CB#$D2#$C1#$CE'') and (Wm.ScrDlg.Ctl[1].Sel = 1) and
        (Wm.ScrDlg.Ctl[3].Sel = 0));
  WmScreenOpen(Wm, Dmg);
  Check(#$C5#$CB#$D2#$C1#$CE': '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1' '#$CE#$C5' '#$C4#$D5#$C2#$CC#$C0#$A4' '#$D7#$A6#$CB#$CE#$CF'', Wm.Count = N0 + 1);
  Press(kEsc, 0);
  Check(#$C5#$CB#$D2#$C1#$CE': Esc '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$C2#$C5#$DA' '#$DA#$CD#$A6#$CE'', (Wm.Count = N0) and not Wm.ScreenApply);
  WmScreenOpen(Wm, Dmg);
  Wm.ScrDlg.Ctl[1].Sel := 0;
  Wm.ScrDlg.Ctl[3].Sel := 2;
  Press(kEnter, 0);
  Check(#$C5#$CB#$D2#$C1#$CE': "'#$FA#$C1#$D3#$D4#$CF#$D3#$D5#$D7#$C1#$D4#$C9'" '#$D7#$A6#$C4#$C4#$C1#$A4' '#$CF#$C2#$D2#$C1#$CE#$C5' '#$CF#$C2#$CF#$CC#$CF#$CE#$C3#$A6' '#$CA' '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$D7#$A6#$CB#$CE#$CF'',
        (Wm.Count = N0) and Wm.ScreenApply and (Wm.ScreenCanvas = 0) and (Wm.ScreenScale = 2));
  Wm.ScreenApply := False;
  WmResize(Wm, 480, 270);
  Check(#$C5#$CB#$D2#$C1#$CE': '#$D0#$A6#$D3#$CC#$D1' '#$DA#$CD#$C5#$CE#$DB#$C5#$CE#$CE#$D1' '#$D0#$CF#$CC#$CF#$D4#$CE#$C1' '#$D6#$CF#$C4#$CE#$C5' '#$D7#$A6#$CB#$CE#$CF' '#$CE#$C5' '#$D7#$C9#$CC#$A6#$DA#$C1#$A4' '#$DA#$C1' '#$CE#$D8#$CF#$C7#$CF'',
        (Wm.ScreenW = 480) and (Wm.Win[0].X + Wm.Win[0].W <= 480) and (Wm.Win[Wm.Count - 1].X + Wm.Win[Wm.Count - 1].W <= 480) and
        (Wm.Win[Wm.Count - 1].Y + Wm.Win[Wm.Count - 1].H <= 270));
  WmResize(Wm, 960, 540);
  Check(#$C5#$CB#$D2#$C1#$CE': '#$DA#$D7#$CF#$D2#$CF#$D4#$CE#$C9#$CA' '#$D7#$A6#$C4#$CC#$A6#$CB': 10 '#$D3' '#$CC#$C9#$DB#$C9#$CC#$CF#$D3#$D8' 10, 0,2 '#$D3' '#$CC#$C9#$DB#$C9#$CC#$CF#$D3#$D8' 1, '#$DE#$C1#$D3' '#$D7#$C9#$CA#$DB#$CF#$D7' '#$C4#$C1#$A4' 0',
        (ScreenRevertSeconds(0, 10000) = 10) and (ScreenRevertSeconds(9800, 10000) = 1) and
        (ScreenRevertSeconds(10000, 10000) = 0) and (ScreenRevertSeconds(12000, 10000) = 0));
  N1 := Wm.Count;
  SetLength(Dmg, 0);
  WmScreenConfirmOpen(Wm, 10, Dmg);
  Check(#$C5#$CB#$D2#$C1#$CE': '#$D7#$A6#$CB#$CE#$CF' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$CF', '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$D3#$C5#$CB#$D5#$CE#$C4#$C9'',
        (Wm.Count = N1 + 1) and (Wm.ConfId <> 0) and (Wm.ConfDlg.Ctl[1].Text = #$F0#$CF#$D7#$C5#$D2#$CE#$C5#$CE#$CE#$D1' '#$DE#$C5#$D2#$C5#$DA' 10 '#$D3''));
  WmScreenConfirmTick(Wm, 7, Dmg);
  Check(#$C5#$CB#$D2#$C1#$CE': '#$D3#$C5#$CB#$D5#$CE#$C4#$C9' '#$D7' '#$D0#$A6#$C4#$D0#$C9#$D3#$A6' '#$CF#$CE#$CF#$D7#$CC#$C0#$C0#$D4#$D8#$D3#$D1'', Wm.ConfDlg.Ctl[1].Text = #$F0#$CF#$D7#$C5#$D2#$CE#$C5#$CE#$CE#$D1' '#$DE#$C5#$D2#$C5#$DA' 7 '#$D3'');
  Press(kEnter, 0);
  Check(#$C5#$CB#$D2#$C1#$CE': Enter '#$D5' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$A6' '#$C3#$C5' "'#$F0#$CF#$D7#$C5#$D2#$CE#$D5#$D4#$C9'" ('#$C2#$C5#$DA#$D0#$C5#$DE#$CE#$C5' '#$DA#$C1' '#$DA#$C1#$CD#$CF#$D7#$DE#$D5#$D7#$C1#$CE#$CE#$D1#$CD')',
        Wm.ConfDlg.Result = 2);
  WmScreenConfirmClose(Wm, Dmg);
  WmScreenConfirmOpen(Wm, 10, Dmg);
  Wm.ConfDlg.Result := 1;
  Check(#$C5#$CB#$D2#$C1#$CE': "'#$EC#$C9#$DB#$C9#$D4#$C9'" '#$D7#$A6#$C4#$C4#$C1#$A4' 1 '#$A6' '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$D7#$A6#$CB#$CE#$CF'',
        (WmScreenConfirmTake(Wm, Dmg) = 1) and (Wm.Count = N1) and (Wm.ConfId = 0));
  Press(kDel, modCtrl or modAlt);
  Press(kTab, modShift);
  Press(kTab, modShift);
  Press(kTab, modShift);
  Press(kTab, modShift);
  Press(kEnter, 0);
  Check(#$D5#$D7#$C1#$C7#$C1': "'#$FA#$C1#$CB#$D2#$C9#$D4#$C9' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'" '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$D7#$A6#$CB#$CE#$CF' '#$D0#$A6#$C4' '#$CE#$C5#$C0'', Wm.Count = N0 - 1);
  Press(kDel, modCtrl or modAlt);
  Press(kTab, modShift);
  Press(kEnter, 0);
  Check(#$D5#$D7#$C1#$C7#$C1': "'#$F7#$C9#$CA#$D4#$C9' '#$DA' '#$CF#$C2#$CF#$CC#$CF#$CE#$CB#$C9'" '#$D0#$D2#$CF#$D3#$C9#$D4#$D8' '#$D7#$C9#$C8#$A6#$C4'', Wm.QuitRequested and (Wm.Count = N0 - 1));
  Wm.QuitRequested := False;
  Press(kDel, modCtrl or modAlt);
  SetLength(Dmg, 0);
  CoreHandle(Wm, Reg, MakeMouse(evMouseDown, 0, 0), Dmg);
  Check(#$D5#$D7#$C1#$C7#$C1': '#$CB#$CC#$A6#$CB' '#$D0#$CF#$DA#$C1' '#$CE#$C5#$C0' '#$CE#$C5' '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$A7#$A7' '#$C2#$C5#$DA' '#$D7#$C9#$C2#$CF#$D2#$D5'', Wm.Count >= N0);
  Press(kEsc, 0);
  Press(kDel, modCtrl or modAlt);
  Press(kTab, modShift);
  Press(kTab, modShift);
  Press(kEnter, 0);
  Check(#$D5#$D7#$C1#$C7#$C1': "'#$EE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1'..." '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$D7#$A6#$CB#$CE#$CF' "'#$EE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1'"', (Wm.AttId = 0) and (Wm.SetId <> 0) and
        (Wm.Win[Wm.Count - 1].Title = #$EE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1''));
  Press(kEnter, 0);
  Check(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1': "'#$F7#$A6#$C4#$CB#$D2#$C9#$D4#$C9'" '#$CE#$C1' '#$D0#$C5#$D2#$DB#$A6#$CA' '#$D3#$D4#$CF#$D2#$A6#$CE#$C3#$A6' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' "'#$E5#$CB#$D2#$C1#$CE'", '#$D3#$D0#$C9#$D3#$CF#$CB' '#$DA#$C1#$CB#$D2#$C9#$D4#$CF'',
        (Wm.SetId = 0) and (Wm.ScrId <> 0) and (Wm.Win[Wm.Count - 1].Title = #$E5#$CB#$D2#$C1#$CE''));
  Press(kEsc, 0);
  WmSettingsOpen(Wm, Dmg);
  Wm.SetDlg.Ctl[1].Sel := 1;
  Press(kEnter, 0);
  Check(#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1': '#$C4#$D2#$D5#$C7#$C1' '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' '#$C3#$C5' "'#$EB#$CC#$C1#$D7#$A6#$C1#$D4#$D5#$D2#$C1'", '#$D5' '#$D3#$D0#$C9#$D3#$CB#$C1#$C8' '#$D0#$CF#$D4#$CF#$DE#$CE#$C9#$CA' '#$D7#$C9#$C2#$A6#$D2'',
        (Wm.KeyId <> 0) and (Wm.Win[Wm.Count - 1].Title = #$EB#$CC#$C1#$D7#$A6#$C1#$D4#$D5#$D2#$C1'') and
        (Wm.KeyDlg.Ctl[1].Sel = RepDelaySel) and (Wm.KeyDlg.Ctl[3].Sel = RepRateSel));
  Wm.KeyDlg.Ctl[1].Sel := 3;
  Wm.KeyDlg.Ctl[3].Sel := 0;
  Press(kEnter, 0);
  Check(#$CB#$CC#$C1#$D7#$A6#$C1#$D4#$D5#$D2#$C1': "'#$FA#$C1#$D3#$D4#$CF#$D3#$D5#$D7#$C1#$D4#$C9'" '#$D7#$A6#$C4#$C4#$C1#$A4' '#$D7#$C9#$C2#$A6#$D2', '#$D7#$A6#$CB#$CE#$CF' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$C9#$CD'',
        Wm.KeyApply and (Wm.KeyDelaySel = 3) and (Wm.KeyRateSel = 0) and (Wm.KeyId <> 0));
  Wm.KeyApply := False;
  Check(#$CB#$CC#$C1#$D7#$A6#$C1#$D4#$D5#$D2#$C1': '#$D7#$C9#$C2#$A6#$D2' '#$C4#$A6#$A4': '#$DA#$C1#$D4#$D2#$C9#$CD#$CB#$C1' 800 '#$CD#$D3', '#$C4#$CF' '#$CE#$C5#$A7' '#$D0#$CF#$D7#$D4#$CF#$D2#$A6#$D7' '#$CE#$C5#$CD#$C1'',
        RepApply(3, 0) and (RepDelayMs = 800) and (RepeatCount(799) = 0) and (RepeatCount(800) = 1));
  Check(#$CB#$CC#$C1#$D7#$A6#$C1#$D4#$D5#$D2#$C1': '#$CE#$CF#$CD#$C5#$D2' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1' '#$CA' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$CD#$A6#$CE#$D1#$A4'',
        (not RepApply(9, 0)) and (not RepApply(0, 9)) and (RepDelayMs = 800));
  RepApply(1, 1);
  Press(kEsc, 0);
  Check(#$CB#$CC#$C1#$D7#$A6#$C1#$D4#$D5#$D2#$C1': Esc '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$D5'', Wm.KeyId = 0);
end;

{ Диспетчер завдань: Ctrl+Shift+Esc, список в╕кон, "Закрити в╕кно", "Перейти", вх╕д з "Уваги". }
procedure TaskMgrSelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  N0, Key, Mods, Want, I: LongInt;

  procedure Press(K, M: LongInt);
  begin
    SetLength(Dmg, 0);
    CoreHandle(Wm, Reg, MakeKey(K, M), Dmg);
    if Length(Dmg) > 0 then
      WmPaint(Wm, F, Dmg);
  end;

begin
  Check('ctrl+shift+esc '#$D2#$CF#$DA#$C2#$C9#$D2#$C1#$A4#$D4#$D8#$D3#$D1'', ParseBinding('ctrl+shift+esc', Key, Mods) and (Key = kEsc) and
        (Mods = modCtrl or modShift));
  BuildShowcase(Wm, F);
  FrameInitScaled(G, ShowcaseWidth, ShowcaseHeight, 1);
  RegInit(Reg);
  RegisterStandard(Reg);
  N0 := Wm.Count;
  Press(kEsc, modCtrl or modShift);
  Check(#$C4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2': '#$D7#$A6#$CB#$CE#$CF' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$CF' '#$D0#$CF#$D7#$C5#$D2#$C8' '#$D5#$D3#$A6#$C8'', (Wm.Count = N0 + 1) and (Wm.Win[Wm.Count - 1].Kind = 7) and
        (Wm.Win[Wm.Count - 1].Title = #$E4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2' '#$DA#$C1#$D7#$C4#$C1#$CE#$D8''));
  Check(#$C4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2': '#$D5' '#$D3#$D0#$C9#$D3#$CB#$D5' '#$D7#$D3#$A6' '#$D7#$A6#$CB#$CE#$C1', '#$CB#$D2#$A6#$CD' '#$CE#$D8#$CF#$C7#$CF'', (Wm.TaskCount = N0) and
        (Wm.TaskDlg.Ctl[0].ItemCount = N0));
  WmPaintAll(Wm, G);
  Check(#$C4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2': '#$DE#$C1#$D3#$D4#$CB#$CF#$D7#$C5' '#$D0#$C5#$D2#$C5#$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D0#$CF#$D7#$CE#$C9#$CD'', SameFrames(F, G));
  Press(kEsc, modCtrl or modShift);
  Check(#$C4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2': '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1' '#$CE#$C5' '#$C4#$D5#$C2#$CC#$C0#$A4' '#$D7#$A6#$CB#$CE#$CF'', Wm.Count = N0 + 1);
  Press(kTab, 0);
  Press(kTab, 0);
  Press(kEnter, 0);
  Check(#$C4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2': "'#$FA#$C1#$CB#$D2#$C9#$D4#$C9' '#$D7#$A6#$CB#$CE#$CF'" '#$D0#$D2#$C9#$C2#$C9#$D2#$C1#$A4' '#$D7#$C9#$C2#$D2#$C1#$CE#$C5', '#$C4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1'',
        (Wm.Count = N0) and (Wm.TaskCount = N0 - 1) and (Wm.TaskId <> 0));
  WmPaintAll(Wm, G);
  Check(#$C4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2': '#$D0#$A6#$D3#$CC#$D1' '#$DA#$C1#$CB#$D2#$C9#$D4#$D4#$D1' '#$CB#$C1#$C4#$D2' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D0#$CF#$D7#$CE#$C9#$CD'', SameFrames(F, G));
  Press(kEsc, 0);
  Check(#$C4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2': Esc '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$C4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2'', (Wm.Count = N0 - 1) and (Wm.TaskId = 0));
  Press(kEsc, modCtrl or modShift);
  Press(kDown, 0);
  Want := Wm.TaskIds[Wm.TaskDlg.Ctl[0].Sel];
  Press(kTab, 0);
  Press(kEnter, 0);
  Check(#$C4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2': "'#$F0#$C5#$D2#$C5#$CA#$D4#$C9'" '#$D7#$C9#$D7#$CF#$C4#$C9#$D4#$D8' '#$D7#$C9#$C2#$D2#$C1#$CE#$C5' '#$D7#$A6#$CB#$CE#$CF' '#$D7#$D0#$C5#$D2#$C5#$C4' '#$A6' '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$C4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2'',
        (Wm.TaskId = 0) and (Wm.Win[Wm.Count - 1].Id = Want) and (Wm.Count = N0 - 1));
  Press(kDel, modCtrl or modAlt);
  Press(kTab, modShift);
  Press(kTab, modShift);
  Press(kTab, modShift);
  Press(kEnter, 0);
  Check(#$C4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2': '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D7#$A6#$CB#$CE#$C1' "'#$F5#$D7#$C1#$C7#$C1'"', (Wm.AttId = 0) and (Wm.TaskId <> 0) and
        (Wm.Win[Wm.Count - 1].Title = #$E4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2' '#$DA#$C1#$D7#$C4#$C1#$CE#$D8''));
  Press(kEnter, 0);
  Check(#$C4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2': Enter '#$DA#$C1' '#$DA#$C1#$CD#$CF#$D7#$DE#$D5#$D7#$C1#$CE#$CE#$D1#$CD' '#$CC#$C9#$DB#$C5' '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$CA#$CF#$C7#$CF'', Wm.TaskId = 0);
  { ус╕ в╕кна закрит╕ з диспетчера: список порожн╕й, кнопки н╕чого не ламають }
  Press(kEsc, modCtrl or modShift);
  while Wm.TaskCount > 0 do
  begin
    Press(kTab, 0);
    Press(kTab, 0);
    Press(kEnter, 0);
    Press(kTab, modShift);
    Press(kTab, modShift);
  end;
  Press(kTab, 0);
  Press(kTab, 0);
  Press(kEnter, 0);
  Press(kTab, 0);
  Press(kEnter, 0);
  Check(#$C4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2': '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D3#$D0#$C9#$D3#$CF#$CB', "'#$FA#$C1#$CB#$D2#$C9#$D4#$C9' '#$D7#$A6#$CB#$CE#$CF'" '#$A6' "'#$F0#$C5#$D2#$C5#$CA#$D4#$C9'" '#$C2#$C5#$DA#$D0#$C5#$DE#$CE#$A6'', Wm.TaskCount = 0);
end;

{ Командер у систем╕: пункти меню, д╕алог п╕дтвердження (безпечне "Скасувати" за замовчуванням),
  нова тека, скасування д╕╖. Н╕чого не викону╓ться, поки д╕алог не п╕дтверджено. }
procedure CommanderUiSelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  Fm: TCommander;
  N0: LongInt;

  procedure Press(K, M: LongInt);
  begin
    SetLength(Dmg, 0);
    CoreHandle(Wm, Reg, MakeKey(K, M), Dmg);
    if Length(Dmg) > 0 then
      WmPaint(Wm, F, Dmg);
  end;

  procedure MenuItem(Down: LongInt);
  var
    I: LongInt;
  begin
    Press(kF1 + 9, 0);
    for I := 1 to Down do
      Press(kDown, 0);
    Press(kEnter, 0);
  end;

begin
  BuildCommanderScene(Wm, F);
  FrameInitScaled(G, ShowcaseWidth, ShowcaseHeight, 1);
  RegInit(Reg);
  RegisterStandard(Reg);
  Fm := Wm.Win[Wm.Count - 1].Fm;
  N0 := Wm.Count;
  Fm.Active := 0;
  Fm.GoTo_(0, '/'#$E4#$CF#$CB#$D5#$CD#$C5#$CE#$D4#$C9'');
  Fm.GoTo_(1, '/');
  Fm.Panel[0].Cursor := 1;       { зв╕т.txt: каталог за назвою, ".." перший }
  Press(kSpace, 0);              { позначено зв╕т.txt }
  MenuItem(1);                   { "Коп╕ювати" }
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': "'#$EB#$CF#$D0#$A6#$C0#$D7#$C1#$D4#$C9'" '#$CC#$C9#$DB#$C5' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$C4#$A6#$C1#$CC#$CF#$C7' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1'',
        (Wm.Count = N0 + 1) and (Wm.FmId <> 0) and (Wm.Win[Wm.Count - 1].Title = #$F0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1'')
        and (not Fm.Fs.Exists('/'#$DA#$D7#$A6#$D4'.txt')));
  WmPaintAll(Wm, G);
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$C4#$A6#$C1#$CC#$CF#$C7': '#$DE#$C1#$D3#$D4#$CB#$CF#$D7#$C5' '#$D0#$C5#$D2#$C5#$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D0#$CF#$D7#$CE#$C9#$CD'', SameFrames(F, G));
  Press(kEnter, 0);
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': Enter '#$DA#$C1' '#$DA#$C1#$CD#$CF#$D7#$DE#$D5#$D7#$C1#$CE#$CE#$D1#$CD' '#$D3#$CB#$C1#$D3#$CF#$D7#$D5#$A4', '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D3#$CB#$CF#$D0#$A6#$CA#$CF#$D7#$C1#$CE#$CF'',
        (Wm.Count = N0) and (Wm.FmId = 0) and (not Fm.Fs.Exists('/'#$DA#$D7#$A6#$D4'.txt')) and (Fm.Pend.Kind = opNone));
  MenuItem(1);
  Press(kEsc, 0);
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': Esc '#$D3#$CB#$C1#$D3#$CF#$D7#$D5#$A4'', (Wm.Count = N0) and (not Fm.Fs.Exists('/'#$DA#$D7#$A6#$D4'.txt')));
  MenuItem(1);
  Press(kTab, modShift);         { з "Скасувати" на "Виконати" }
  Press(kEnter, 0);
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': "'#$F7#$C9#$CB#$CF#$CE#$C1#$D4#$C9'" '#$CB#$CF#$D0#$A6#$C0#$A4'', (Wm.Count = N0) and Fm.Fs.Exists('/'#$DA#$D7#$A6#$D4'.txt') and (Fm.LastDone = 1));
  WmPaintAll(Wm, G);
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$D0#$A6#$D3#$CC#$D1' '#$C4#$A6#$A7' '#$CB#$C1#$C4#$D2' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D0#$CF#$D7#$CE#$C9#$CD'', SameFrames(F, G));
  { друге коп╕ювання того самого: файл уже ╓, його пропущено, не перезаписано }
  Fm.Panel[0].Marked[1] := True;
  MenuItem(1);
  Press(kTab, modShift);
  Press(kEnter, 0);
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$A6#$D3#$CE#$D5#$C0#$DE#$C5' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$DA#$C1#$D0#$C9#$D3#$D5#$A4#$D4#$D8#$D3#$D1'', (Fm.LastDone = 0) and (Fm.LastSkipped = 1));
  Fm.Panel[0].Marked[1] := False;
  MenuItem(5);                   { "Скасувати д╕ю" }
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': "'#$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9' '#$C4#$A6#$C0'" '#$D0#$D2#$C9#$C2#$C9#$D2#$C1#$A4' '#$CB#$CF#$D0#$A6#$C0'', not Fm.Fs.Exists('/'#$DA#$D7#$A6#$D4'.txt'));
  { видалення йде в Кошик п╕сля п╕дтвердження }
  Fm.Panel[0].Cursor := 2;       { лист.txt }
  MenuItem(3);                   { "Видалити" }
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': "'#$F7#$C9#$C4#$C1#$CC#$C9#$D4#$C9'" '#$C2#$C5#$DA' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D7#$C9#$C4#$C1#$CC#$D1#$A4'',
        Fm.Fs.Exists('/'#$E4#$CF#$CB#$D5#$CD#$C5#$CE#$D4#$C9'/'#$CC#$C9#$D3#$D4'.txt') and (Wm.FmId <> 0));
  Press(kTab, modShift);
  Press(kEnter, 0);
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$C5' '#$D7#$C9#$C4#$C1#$CC#$C5#$CE#$CE#$D1' '#$D0#$C5#$D2#$C5#$CE#$CF#$D3#$C9#$D4#$D8' '#$D5' '#$EB#$CF#$DB#$C9#$CB'',
        (not Fm.Fs.Exists('/'#$E4#$CF#$CB#$D5#$CD#$C5#$CE#$D4#$C9'/'#$CC#$C9#$D3#$D4'.txt')) and (Fm.LastDone = 1));
  MenuItem(5);
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$D3#$CB#$C1#$D3#$D5#$D7#$C1#$CE#$CE#$D1' '#$D7#$C9#$C4#$C1#$CC#$C5#$CE#$CE#$D1' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$C6#$C1#$CA#$CC'', Fm.Fs.Exists('/'#$E4#$CF#$CB#$D5#$CD#$C5#$CE#$D4#$C9'/'#$CC#$C9#$D3#$D4'.txt'));
  { нова тека }
  MenuItem(4);
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': "'#$EE#$CF#$D7#$C1' '#$D4#$C5#$CB#$C1'" '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$C4#$A6#$C1#$CC#$CF#$C7' '#$A6#$DA' '#$CE#$C1#$DA#$D7#$CF#$C0'', (Wm.FmId <> 0) and (Wm.Win[Wm.Count - 1].Title = #$EE#$CF#$D7#$C1' '#$D4#$C5#$CB#$C1''));
  Press(Ord('n'), 0); Press(Ord('t'), 0);
  Press(kEnter, 0);
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$CE#$CF#$D7#$C1' '#$D4#$C5#$CB#$C1' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$C1' '#$DA' '#$D7#$D7#$C5#$C4#$C5#$CE#$CF#$C0' '#$CE#$C1#$DA#$D7#$CF#$C0'', Fm.Fs.IsDir('/'#$E4#$CF#$CB#$D5#$CD#$C5#$CE#$D4#$C9'/nt') and (Wm.FmId = 0));
  MenuItem(4);
  Press(kEnter, 0);
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$CE#$C1#$DA#$D7#$C1' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D3#$D4#$D7#$CF#$D2#$C0#$A4', '#$C4#$A6#$C1#$CC#$CF#$C7' '#$DA#$C1#$CB#$D2#$C9#$D4#$CF'', (Wm.FmId = 0) and (Wm.Count = N0));
  { друга панель ╕ "Нагору" через меню "Панель" }
  Press(kF1 + 9, 0);
  Press(kRight, 0);
  Press(kDown, 0);
  Press(kEnter, 0);
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': "'#$B6#$CE#$DB#$C1' '#$D0#$C1#$CE#$C5#$CC#$D8'" '#$CD#$A6#$CE#$D1#$A4' '#$C1#$CB#$D4#$C9#$D7#$CE#$D5'', Fm.Active = 1);
  { команда без командера у передньому в╕кн╕ ╕гнору╓ться }
  Wm.Win[Wm.Count - 1].Kind := 1;
  SetLength(Dmg, 0);
  WmCommanderCmd(Wm, cmFmDelete, Dmg);
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$C2#$C5#$DA' '#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2#$C1' '#$D5' '#$D0#$C5#$D2#$C5#$C4#$CE#$D8#$CF#$CD#$D5' '#$D7#$A6#$CB#$CE#$A6' '#$A6#$C7#$CE#$CF#$D2#$D5#$A4#$D4#$D8#$D3#$D1'', Wm.FmId = 0);
end;

{ Шари в╕кон (╕дея з вивчення Lisa, сво╖ми словами): д╕алоги системи лежать над звичайними в╕кнами,
  ╕ п╕дняття звичайного в╕кна не хова╓ д╕алог. ╤накше невидимий д╕алог блоку╓ команди. }
procedure LayerSelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  N0, TopId, Below: LongInt;

  procedure Press(K, M: LongInt);
  begin
    SetLength(Dmg, 0);
    CoreHandle(Wm, Reg, MakeKey(K, M), Dmg);
    if Length(Dmg) > 0 then
      WmPaint(Wm, F, Dmg);
  end;

begin
  BuildShowcase(Wm, F);
  FrameInitScaled(G, ShowcaseWidth, ShowcaseHeight, 1);
  RegInit(Reg);
  RegisterStandard(Reg);
  N0 := Wm.Count;
  Press(kDel, modCtrl or modAlt);
  TopId := Wm.Win[Wm.Count - 1].Id;
  Press(kTab, modAlt);
  Check(#$DB#$C1#$D2#$C9': Alt+Tab '#$CE#$C5' '#$D7#$C9#$CE#$CF#$D3#$C9#$D4#$D8' '#$DA#$D7#$C9#$DE#$C1#$CA#$CE#$C5' '#$D7#$A6#$CB#$CE#$CF' '#$CE#$C1#$C4' '#$C4#$A6#$C1#$CC#$CF#$C7#$CF#$CD' "'#$F5#$D7#$C1#$C7#$C1'"',
        (Wm.Win[Wm.Count - 1].Id = TopId) and (Wm.Win[Wm.Count - 1].Kind = 7));
  WmPaintAll(Wm, G);
  Check(#$DB#$C1#$D2#$C9': '#$D0#$A6#$D3#$CC#$D1' Alt+Tab '#$CB#$C1#$C4#$D2' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D0#$CF#$D7#$CE#$C9#$CD'', SameFrames(F, G));
  Press(kEsc, 0);
  Check(#$DB#$C1#$D2#$C9': Esc '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$C4#$A6#$C1#$CC#$CF#$C7', '#$DD#$CF' '#$CC#$C9#$DB#$C9#$D7#$D3#$D1' '#$DA#$D7#$C5#$D2#$C8#$D5'', Wm.Count = N0);
  Press(kEsc, modCtrl or modShift);
  TopId := Wm.Win[Wm.Count - 1].Id;
  Below := Wm.Win[Wm.Count - 2].Id;
  Press(kTab, modAlt);
  Check(#$DB#$C1#$D2#$C9': '#$C4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2' '#$DA#$C1#$D7#$C4#$C1#$CE#$D8' '#$D4#$C5#$D6' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA#$D7#$C5#$D2#$C8#$D5'', Wm.Win[Wm.Count - 1].Id = TopId);
  Check(#$DB#$C1#$D2#$C9': '#$DA#$D7#$C9#$DE#$C1#$CA#$CE#$A6' '#$D7#$A6#$CB#$CE#$C1' '#$D0#$A6#$C4' '#$C4#$A6#$C1#$CC#$CF#$C7#$CF#$CD' '#$D5#$D3#$C5' '#$D6' '#$CD#$A6#$CE#$D1#$C0#$D4#$D8#$D3#$D1' '#$CD#$A6#$D3#$C3#$D1#$CD#$C9'', Wm.Win[Wm.Count - 2].Id <> Below);
  Press(kEsc, 0);
  Check(#$DB#$C1#$D2#$C9': Esc '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$C4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2'', Wm.Count = N0);
end;

{ Запуск Командера системною командою (Super+E): в╕кно, його меню, повторний виклик не дублю╓. }
procedure FilesLaunchSelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  N0, Key, Mods: LongInt;

  procedure Press(K, M: LongInt);
  begin
    SetLength(Dmg, 0);
    CoreHandle(Wm, Reg, MakeKey(K, M), Dmg);
    if Length(Dmg) > 0 then
      WmPaint(Wm, F, Dmg);
  end;

begin
  Check('super+e '#$D2#$CF#$DA#$C2#$C9#$D2#$C1#$A4#$D4#$D8#$D3#$D1'', ParseBinding('super+e', Key, Mods) and (Key = Ord('e')) and (Mods = modSuper));
  BuildShowcase(Wm, F);
  FrameInitScaled(G, ShowcaseWidth, ShowcaseHeight, 1);
  RegInit(Reg);
  RegisterStandard(Reg);
  N0 := Wm.Count;
  Press(Ord('e'), modSuper);
  Check(#$C6#$C1#$CA#$CC#$C9': Super+E '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2'', (Wm.Count = N0 + 1) and (Wm.Win[Wm.Count - 1].Kind = 8) and
        (Wm.Win[Wm.Count - 1].AppId = AppCommander));
  Check(#$C6#$C1#$CA#$CC#$C9': '#$D5' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CB#$D5' '#$D3#$CB#$C1#$DA#$C1#$CE#$CF', '#$DD#$CF' '#$C6#$C1#$CA#$CC#$C9' '#$C4#$C5#$CD#$CF#$CE#$D3#$D4#$D2#$C1#$C3#$A6#$CA#$CE#$A6'',
        Pos(#$C4#$C5#$CD#$CF'', Wm.Win[Wm.Count - 1].Title) > 0);
  Check(#$C6#$C1#$CA#$CC#$C9': '#$C7#$CC#$CF#$C2#$C1#$CC#$D8#$CE#$C5' '#$CD#$C5#$CE#$C0' '#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2#$C1' '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$D5' power-'#$C7#$D2#$D5#$D0#$D5'',
        (Wm.Apps[AppCommander].MenuCount[0] = 11) and
        (Wm.Apps[AppCommander].MenuItems[0, 5].Text = #$F3#$D0#$CF#$D2#$CF#$D6#$CE#$C9#$D4#$C9' '#$EB#$CF#$DB#$C9#$CB'...') and
        (Wm.Apps[AppCommander].MenuCount[1] = 2) and
        (Wm.Apps[AppCommander].MenuName[2] = #$F7#$A6#$CB#$CE#$CF'') and
        (Wm.Apps[AppCommander].MenuItems[0, 6].Cmd = MiSeparator) and
        (Wm.Apps[AppCommander].MenuItems[0, 7].Text = #$F0#$C5#$D2#$C5#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C9#$D4#$C9'') and
        (Wm.Apps[AppCommander].MenuItems[0, 7].Cmd = MiDisabled) and
        (Wm.Apps[AppCommander].MenuItems[0, 7].Hint = #$F0#$CF#$D4#$D2#$A6#$C2#$CE#$C5' '#$D1#$C4#$D2#$CF'') and
        (Wm.Apps[AppCommander].MenuItems[0, 8].Text = #$F7#$C9#$CD#$CB#$CE#$D5#$D4#$C9'') and
        (Wm.Apps[AppCommander].MenuItems[0, 8].Cmd = MiDisabled) and
        (Wm.Apps[AppCommander].MenuItems[0, 9].Cmd = MiSeparator) and
        (Wm.Apps[AppCommander].MenuItems[0, 10].Cmd = cmClose));
  WmPaintAll(Wm, G);
  Check(#$C6#$C1#$CA#$CC#$C9': '#$DE#$C1#$D3#$D4#$CB#$CF#$D7#$C5' '#$D0#$C5#$D2#$C5#$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D0#$CF#$D7#$CE#$C9#$CD'', SameFrames(F, G));
  Press(Ord('e'), modSuper);
  Check(#$C6#$C1#$CA#$CC#$C9': '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C9#$CA' Super+E '#$CE#$C5' '#$C4#$D5#$C2#$CC#$C0#$A4' '#$D7#$A6#$CB#$CE#$CF'', Wm.Count = N0 + 1);
  Press(kDown, 0);
  Press(kF1 + 9, 0);
  Press(kDown, 0);
  Press(kEnter, 0);
  Check(#$C6#$C1#$CA#$CC#$C9': "'#$EB#$CF#$D0#$A6#$C0#$D7#$C1#$D4#$C9'" '#$DA' '#$CD#$C5#$CE#$C0' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1'', Wm.FmId <> 0);
  Press(kEsc, 0);
  Check(#$C6#$C1#$CA#$CC#$C9': Esc '#$D3#$CB#$C1#$D3#$CF#$D7#$D5#$A4', '#$D7#$A6#$CB#$CE#$CF' '#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2#$C1' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1'', (Wm.FmId = 0) and (Wm.Count = N0 + 1));
  Press(kDel, 0);
  Press(Ord('w'), 0);
  Press(kF1 + 3, modAlt);
  Check(#$C6#$C1#$CA#$CC#$C9': Alt+F4 '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2'', Wm.Count = N0);
end;

procedure CellsSelfTest;
var
  F: TFrame;
  C: TCell;
  I, X, Y, Bad: LongInt;

  { Кл╕тинку з символом Ch малю╓ у F (7 на 9) ╕ пор╕вню╓ з еталоном ╕з 9 рядк╕в. }
  function Art(Ch, Attr: LongInt; const Rows: array of string): Boolean;
  var
    Px, Py: LongInt;
  begin
    C.Ch := Ch;
    C.Attr := Attr;
    FrameInit(F, CellW, CellH);
    DrawCell(F, 0, 0, C);
    Result := True;
    for Py := 0 to CellH - 1 do
      for Px := 0 to CellW - 1 do
        if FrameGet(F, Px, Py) <> (Rows[Py][Px + 1] = '#') then
          Result := False;
  end;

begin
  Bad := 0;
  for I := $20 to $7E do
    if not HasGlyph(I) then
      Inc(Bad);
  Check(#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$C9': '#$D5#$D3#$A6' '#$D7#$C9#$C4#$C9#$CD#$A6' '#$DA#$CE#$C1#$CB#$C9' ASCII '#$CD#$C1#$C0#$D4#$D8' '#$CC#$A6#$D4#$C5#$D2#$D5'', Bad = 0);
  Check(#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$C9': '#$80' '#$C3#$C5' '#$CC#$A6#$CE#$A6#$D1' '#$DE#$C5#$D2#$C5#$DA' '#$C3#$C5#$CE#$D4#$D2'',
    Art($2500, 0, ['.......', '.......', '.......', '.......', '#######', '.......', '.......', '.......', '.......']));
  Check(#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$C9': '#$81' '#$C3#$C5' '#$CC#$A6#$CE#$A6#$D1' '#$DE#$C5#$D2#$C5#$DA' '#$C3#$C5#$CE#$D4#$D2'',
    Art($2502, 0, ['...#...', '...#...', '...#...', '...#...', '...#...', '...#...', '...#...', '...#...', '...#...']));
  Check(#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$C9': '#$82' '#$DA''''#$A4#$C4#$CE#$D5#$A4' '#$D0#$D2#$C1#$D7#$CF' '#$CA' '#$CE#$C9#$DA'',
    Art($250C, 0, ['.......', '.......', '.......', '.......', '...####', '...#...', '...#...', '...#...', '...#...']));
  Check(#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$C9': '#$BE' '#$CD#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$C3#$C5#$CE#$D4#$D2' '#$A6' '#$DA''''#$A4#$C4#$CE#$C1#$CE#$A6' '#$CB#$D5#$D4#$C9'',
    Art($256C, 0, ['..#.#..', '..#.#..', '..#.#..', '###.###', '.......', '###.###', '..#.#..', '..#.#..', '..#.#..']));
  Check(#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$C9': '#$A5' '#$CD#$C1#$A4' '#$D7#$C9#$C7#$CE#$D5#$D4#$A6' '#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$A6' '#$CC#$A6#$CE#$A6#$A7'',
    Art($2554, 0, ['.......', '.......', '.......', '..#####', '..#....', '..#.###', '..#.#..', '..#.#..', '..#.#..']));
  Check(#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$C9': '#$BC' ('#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C1' '#$C7#$CF#$D2#$C9#$DA#$CF#$CE#$D4#$C1#$CC#$D8', '#$CF#$C4#$C9#$CE#$C1#$D2#$CE#$C1' '#$D7#$C5#$D2#$D4#$C9#$CB#$C1#$CC#$D8') '#$D2#$CF#$DA#$D2#$C9#$D7#$C1#$A4' '#$D7#$C5#$D2#$D4#$C9#$CB#$C1#$CC#$D8' '#$CD#$A6#$D6' '#$CC#$A6#$CE#$A6#$D1#$CD#$C9'',
    Art($256A, 0, ['...#...', '...#...', '...#...', '#######', '.......', '#######', '...#...', '...#...', '...#...']));
  Check(#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$C9': '#$A6#$CE#$D7#$C5#$D2#$D3#$A6#$D1' '#$CD#$C1#$CC#$C0#$A4' '#$DE#$CF#$D2#$CE#$C5' '#$D4#$CC#$CF'', Art(32, AttrInverse, ['#######', '#######', '#######', '#######', '#######', '#######', '#######', '#######', '#######']));
  Check(#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$C9': '#$D0#$A6#$C4#$CB#$D2#$C5#$D3#$CC#$C5#$CE#$CE#$D1' '#$DA#$C1#$CA#$CD#$C1#$A4' '#$CE#$C9#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB'',
    Art(32, AttrUnderline, ['.......', '.......', '.......', '.......', '.......', '.......', '.......', '.......', '#######']));
  Check(#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$C9': '#$8D' '#$DA#$C1#$D0#$CF#$D7#$CE#$C0#$A4' '#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$D5'', Art($2588, 0, ['#######', '#######', '#######', '#######', '#######', '#######', '#######', '#######', '#######']));
  Check(#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$C9': '#$8B' '#$D7#$C5#$D2#$C8#$CE#$D1' '#$D0#$CF#$CC#$CF#$D7#$C9#$CE#$C1'', Art($2580, 0, ['#######', '#######', '#######', '#######', '.......', '.......', '.......', '.......', '.......']));
  Check(#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$C9': CP437 '#$D2#$C1#$CD#$CB#$C9' '#$D7#$A6#$C4#$CF#$C2#$D2#$C1#$D6#$C1#$C0#$D4#$D8#$D3#$D1' '#$D7' Unicode',
    (Cp437ToUnicode($C9) = $2554) and (Cp437ToUnicode($CD) = $2550) and (Cp437ToUnicode($BA) = $2551) and
    (Cp437ToUnicode($DB) = $2588) and (Cp437ToUnicode($B0) = $2591) and (Cp437ToUnicode(65) = 65) and (Cp437ToUnicode(7) = 32));
  Check(#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$C9': IsBoxChar '#$D2#$CF#$DA#$D2#$A6#$DA#$CE#$D1#$A4' '#$D2#$C1#$CD#$CB#$C9' '#$CA' '#$CC#$A6#$D4#$C5#$D2#$C9'', IsBoxChar($2554) and IsBoxChar($2588) and (not IsBoxChar(65)));
  { ключова властив╕сть: сус╕дн╕ кл╕тинки з'╓днуються без розрив╕в }
  FrameInit(F, CellW * 2, CellH);
  C.Ch := $2500;
  C.Attr := 0;
  DrawCell(F, 0, 0, C);
  DrawCell(F, CellW, 0, C);
  Bad := 0;
  for X := 0 to CellW * 2 - 1 do
    if not FrameGet(F, X, 4) then
      Inc(Bad);
  Check(#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$C9': '#$C7#$CF#$D2#$C9#$DA#$CF#$CE#$D4#$C1#$CC#$D8#$CE#$A6' '#$CC#$A6#$CE#$A6#$A7' '#$C4#$D7#$CF#$C8' '#$D3#$D5#$D3#$A6#$C4#$CE#$A6#$C8' '#$CB#$CC#$A6#$D4#$C9#$CE#$CF#$CB' '#$DA#$CC#$C9#$D4#$A6'', Bad = 0);
  Y := 0;
  Check(#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$C9': '#$D0#$CF#$DA#$C1' '#$D3#$A6#$D4#$CB#$CF#$C0' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D0#$C9#$DB#$C5#$D4#$D8#$D3#$D1'', Y = 0);
  GridInit(GTest, 5, 2);
  GridPut(GTest, 9, 9, 65, 0);
  GridPut(GTest, -1, 0, 65, 0);
  GridText(GTest, 3, 0, #$C1#$C2#$D7#$C7'', 0);
  Check(#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$C9': '#$D4#$C5#$CB#$D3#$D4' '#$CF#$C2#$D2#$A6#$DA#$C1#$A4#$D4#$D8#$D3#$D1' '#$CD#$C5#$D6#$C5#$C0' '#$D3#$A6#$D4#$CB#$C9'', (GTest.Cell[3].Ch = $0430) and (GTest.Cell[4].Ch = $0431) and (GTest.Cell[GridColsMax].Ch = 32));
end;

var
  GSurf: TSurface;
  AppWm: TWm;
  GCells: TCellGrid;

function UkAlphabetReachable: Boolean;
const
  Alphabet = #$E1#$E2#$F7#$E7#$BD#$E4#$E5#$B4#$F6#$FA#$E9#$B6#$B7#$EA#$EB#$EC#$ED#$EE#$EF#$F0#$F2#$F3#$F4#$F5#$E6#$E8#$E3#$FE#$FB#$FD#$F8#$E0#$F1#$C1#$C2#$D7#$C7#$AD#$C4#$C5#$A4#$D6#$DA#$C9#$A6#$A7#$CA#$CB#$CC#$CD#$CE#$CF#$D0#$D2#$D3#$D4#$D5#$C6#$C8#$C3#$DE#$DB#$DD#$D8#$C0#$D1'';
var
  K, M, I, N: LongInt;
  Seen, T, Ch: string;
begin
  Seen := '';
  for M := 0 to 1 do
    for K := Ord('a') to kSlash do
    begin
      T := KeyText(LayoutUk, K, M * modShift);
      if (T <> '') and (Pos(T, Seen) = 0) then
        Seen := Seen + T;
    end;
  Result := True;
  I := 1;
  while I <= Length(Alphabet) do
  begin
    N := 2;
    Ch := Copy(Alphabet, I, N);
    if Pos(Ch, Seen) = 0 then
      Result := False;
    Inc(I, N);
  end;
end;

function RepeatNeverDecreases: Boolean;
var
  T, Prev, Cur: LongInt;
begin
  Result := True;
  Prev := 0;
  for T := 0 to 6000 do
  begin
    Cur := RepeatCount(T);
    if Cur < Prev then
      Result := False;
    Prev := Cur;
  end;
end;

procedure ProtoSelfTest;
var
  Reg: TCmdRegistry;
  Dmg: TRegion;
  Wm: TWm;
  F, G: TFrame;
  D: TRegion;
  Cells: array[0..2] of TCell;
  Ok: Boolean;
  GK, GM: LongInt;
begin
  Check(#$CB#$CC#$C1#$D7#$A6#$DB#$A6': '#$CC#$A6#$D4#$C5#$D2#$C1', Shift+'#$CC#$A6#$D4#$C5#$D2#$C1', Ctrl+'#$CC#$A6#$D4#$C5#$D2#$C1', Alt+'#$CC#$A6#$D4#$C5#$D2#$C1'',
        (PhysKey(Ord('a'), 0) = $03001E61) and (PhysKey(Ord('a'), 1) = $01011E41 + $02000000) and
        (PhysKey(Ord('c'), 2) = $03040 * 0 + ((3 shl 24) or (4 shl 16) or ($2E shl 8) or 3)) and
        (PhysKey(Ord('x'), 4) = ((3 shl 24) or (8 shl 16) or ($2D shl 8))));
  Check(#$CB#$CC#$C1#$D7#$A6#$DB#$A6': '#$D2#$CF#$DA#$C4#$A6#$CC#$CF#$D7#$A6' '#$DA#$CE#$C1#$CB#$C9' '#$CA' Shift',
        (PhysKey(kDot, 0) = ((3 shl 24) or (52 shl 8) or Ord('.'))) and
        (PhysKey(kSemicolon, 1) = ((3 shl 24) or (1 shl 16) or (39 shl 8) or Ord(':'))) and
        (PhysKey(Ord('9'), 1) = ((3 shl 24) or (1 shl 16) or (10 shl 8) or Ord('('))) and
        (PhysKey(kLBracket, 0) = ((3 shl 24) or (26 shl 8) or Ord('['))) and
        (PhysKey(kQuote, 1) = ((3 shl 24) or (1 shl 16) or (40 shl 8) or Ord('"'))));
  Check(#$C1#$D7#$D4#$CF#$D0#$CF#$D7#$D4#$CF#$D2' '#$DA#$C1' '#$C7#$A6#$D0#$C5#$D2#$C2#$CF#$CC#$CF#$C0': '#$C4#$CF' '#$DA#$C1#$D4#$D2#$C9#$CD#$CB#$C9' '#$CE#$A6#$DE#$CF#$C7#$CF', '#$DB#$D7#$C9#$C4#$CB#$A6#$D3#$D4#$D8' '#$DA#$D2#$CF#$D3#$D4#$C1#$A4', '#$CE#$C1#$D0#$D2#$C9#$CB#$A6#$CE#$C3#$A6' '#$CE#$C1#$C2#$CC#$C9#$D6#$C1#$A4#$D4#$D8#$D3#$D1' '#$C4#$CF' '#$CD#$C1#$CB#$D3#$C9#$CD#$D5#$CD#$D5'',
        (RepeatCount(0) = 0) and (RepeatCount(RepDelayMs - 1) = 0) and (RepeatCount(RepDelayMs) = 1) and
        (RepeatCount(RepDelayMs + 1000) - RepeatCount(RepDelayMs) < RepeatCount(RepDelayMs + 2000) - RepeatCount(RepDelayMs + 1000)) and
        (RepeatCount(RepDelayMs + 21000) - RepeatCount(RepDelayMs + 20000) >= RepRateMax - 3) and
        (RepeatCount(RepDelayMs + 21000) - RepeatCount(RepDelayMs + 20000) <= RepRateMax));
  Check(#$C1#$D7#$D4#$CF#$D0#$CF#$D7#$D4#$CF#$D2': '#$CE#$A6#$CB#$CF#$CC#$C9' '#$CE#$C5' '#$D3#$D0#$C1#$C4#$C1#$A4' '#$DA' '#$DE#$C1#$D3#$CF#$CD'', RepeatNeverDecreases);
  Check(#$C1#$D7#$D4#$CF#$D0#$CF#$D7#$D4#$CF#$D2': '#$D0#$CF#$D7#$D4#$CF#$D2#$C0#$C0#$D4#$D8#$D3#$D1' '#$D4#$C5#$CB#$D3#$D4#$CF#$D7#$A6' '#$CA' '#$D2#$C5#$C4#$C1#$C7#$D5#$D7#$C1#$CC#$D8#$CE#$A6' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6', '#$D3#$CC#$D5#$D6#$C2#$CF#$D7#$A6' '#$CE#$A6'',
        KeyRepeats(Ord('a')) and KeyRepeats(kBackspace) and KeyRepeats(kLeft) and KeyRepeats(kDel) and
        KeyRepeats(kSpace) and KeyRepeats(kSlash) and KeyRepeats(Ord('5')) and
        (not KeyRepeats(kEsc)) and (not KeyRepeats(kF1)) and (not KeyRepeats(kF1 + 11)) and
        (not KeyRepeats(kSuper)) and (not KeyRepeats(kLayout)) and (not KeyRepeats(0)));
  Check(#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1': '#$F3#$FB#$E1' '#$C4#$C1#$A4' '#$CC#$C1#$D4#$C9#$CE#$CB#$D5', '#$F5#$EB#$F2' '#$C4#$C1#$A4' '#$EA#$E3#$F5#$EB#$E5#$EE' '#$DA#$C1' '#$D4#$A6#$A4#$C0' '#$D3#$C1#$CD#$CF#$C0' '#$C6#$A6#$DA#$C9#$DE#$CE#$CF#$C0' '#$CB#$CC#$C1#$D7#$A6#$DB#$C5#$C0'',
        (KeyText(LayoutUs, Ord('q'), 0) = 'q') and (KeyText(LayoutUk, Ord('q'), 0) = #$CA'') and
        (KeyText(LayoutUk, Ord('q'), modShift) = #$EA'') and (KeyText(LayoutUk, Ord('s'), 0) = #$A6'') and
        (KeyText(LayoutUk, kRBracket, 0) = #$A7'') and (KeyText(LayoutUk, kQuote, modShift) = #$B4'') and
        (KeyText(LayoutUk, kBackslash, 0) = #$AD'') and (KeyText(LayoutUk, kSlash, 0) = '.') and
        (KeyText(LayoutUk, kSlash, modShift) = ',') and (KeyText(LayoutUk, Ord('2'), modShift) = '"') and
        (KeyText(LayoutUk, Ord('6'), modShift) = ':') and (KeyText(LayoutUs, Ord('2'), modShift) = '@'));
  Check(#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1': '#$D3#$D0#$CF#$CC#$D5#$DE#$C5#$CE#$CE#$D1' '#$DA' Ctrl, Alt, Super '#$D4#$C5#$CB#$D3#$D4#$D5' '#$CE#$C5' '#$C4#$C1#$C0#$D4#$D8' '#$D7' '#$D6#$CF#$C4#$CE#$A6#$CA' '#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$C3#$A6'',
        (KeyText(LayoutUk, Ord('s'), modCtrl) = '') and (KeyText(LayoutUk, Ord('a'), modAlt) = '') and
        (KeyText(LayoutUs, Ord('e'), modSuper) = '') and (KeyText(LayoutUk, kSpace, 0) = ' '));
  Check(#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1': '#$D5#$D3#$A6' 66 '#$CC#$A6#$D4#$C5#$D2' '#$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$CF#$A7' '#$C1#$C2#$C5#$D4#$CB#$C9' '#$C4#$CF#$D3#$D1#$D6#$CE#$A6' '#$DA' '#$CB#$CC#$C1#$D7#$A6#$C1#$D4#$D5#$D2#$C9'', UkAlphabetReachable);
  Check(#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1': '#$C2#$C1#$CA#$D4' '#$C4#$CC#$D1' fp: ASCII '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1', '#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$D1' '#$CA#$C4#$C5' '#$D7' '#$D3#$CC#$CF#$D4#$C9' '#$DB#$D2#$C9#$C6#$D4#$D5'',
        (FpByteOfText('a') = Ord('a')) and (FpByteOfText(#$E1'') = $80) and (FpByteOfText(#$D1'') = $F5) and
        (FpByteOfText(#$AD'') = $80 + 33 + 4) and (FpByteOfText('EUR') = 0) and (FpByteOfText('ab') = 0));
  LayoutCur := LayoutUk;
  Check(#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1' '#$F5#$EB#$F2': fp '#$CF#$D4#$D2#$C9#$CD#$D5#$A4' '#$D3#$CC#$CF#$D4' '#$CC#$A6#$D4#$C5#$D2#$C9' '#$CA' '#$C6#$A6#$DA#$C9#$DE#$CE#$C9#$CA' '#$D3#$CB#$C1#$CE'-'#$CB#$CF#$C4' (Ctrl+S '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' Ctrl+S)',
        (PhysKey(Ord('q'), 0) = ((3 shl 24) or ($10 shl 8) or FpByteOfText(#$CA''))) and
        (PhysKey(Ord('s'), modCtrl) = ((3 shl 24) or (4 shl 16) or ($1F shl 8) or 19)));
  LayoutCur := LayoutUs;
  Check(#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1': Alt+Shift '#$C4#$C1#$A4' '#$D0#$CF#$C4#$A6#$C0' layout, '#$D1#$CB#$D5' '#$D6#$D5#$D2#$CE#$C1#$CC' '#$A6' '#$D2#$CF#$DA#$C2#$A6#$D2' '#$DA#$CE#$C1#$C0#$D4#$D8'',
        ParseBinding('layout', GK, GM) and (GK = kLayout) and (KeyName(kLayout) = 'layout'));
  LayoutCur := LayoutUs;
  begin
    FillChar(AppWm, SizeOf(AppWm), 0);
    WmInit(AppWm, 480, 270);
    RegInit(Reg);
    SetLength(Dmg, 0);
    CoreHandle(AppWm, Reg, MakeKey(kLayout, modShift), Dmg);
    Check(#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1': '#$D0#$CF#$C4#$A6#$D1' layout '#$D0#$C5#$D2#$C5#$CD#$C9#$CB#$C1#$A4' '#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$D5' '#$CA' '#$D0#$C5#$D2#$C5#$CD#$C1#$CC#$D8#$CF#$D7#$D5#$A4' '#$D3#$D4#$D2#$A6#$DE#$CB#$D5'',
          (LayoutCur = LayoutUk) and (Length(Dmg) > 0));
    CoreHandle(AppWm, Reg, MakeKey(kLayout, 0), Dmg);
    Check(#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1': '#$C4#$D2#$D5#$C7#$C5' '#$D0#$C5#$D2#$C5#$CD#$C9#$CB#$C1#$CE#$CE#$D1' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$F3#$FB#$E1'', LayoutCur = LayoutUs);
  end;
  Check(#$CB#$CC#$C1#$D7#$A6#$DB#$A6': Home, End, PgUp, PgDn, Del, Ins '#$C4#$CF#$C8#$CF#$C4#$D1#$D4#$D8' '#$C4#$CF' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$DA#$A6' '#$D3#$D7#$CF#$A7#$CD#$C9' '#$D3#$CB#$C1#$CE'-'#$CB#$CF#$C4#$C1#$CD#$C9'',
        (PhysKey(kHome, 0) = ((3 shl 24) or ($47 shl 8))) and (PhysKey(kEnd, 0) = ((3 shl 24) or ($4F shl 8))) and
        (PhysKey(kPgUp, 0) = ((3 shl 24) or ($49 shl 8))) and (PhysKey(kPgDn, 0) = ((3 shl 24) or ($51 shl 8))) and
        (PhysKey(kDel, 0) = ((3 shl 24) or ($53 shl 8))) and (PhysKey(kIns, 0) = ((3 shl 24) or ($52 shl 8))) and
        (PhysKey(kDel, 1) = ((3 shl 24) or (1 shl 16) or ($53 shl 8))));
  Check(#$CB#$CC#$C1#$D7#$A6#$DB#$A6': Ctrl+Alt+F1..F12 '#$DA#$C1#$D2#$C5#$DA#$C5#$D2#$D7#$CF#$D7#$C1#$CE#$A6', '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$A6' '#$CE#$C5' '#$D7#$A6#$C4#$C4#$C1#$C0#$D4#$D8#$D3#$D1'',
        (PhysKey(kF1 + 1, modCtrl or modAlt) = 0) and (PhysKey(kF1, modCtrl or modAlt) = 0) and
        (PhysKey(kF1 + 1, modAlt) <> 0));
  Check(#$CB#$CC#$C1#$D7#$A6#$DB#$A6': Super-'#$D3#$D0#$CF#$CC#$D5#$DE#$C5#$CE#$CE#$D1', '#$CE#$C5' '#$DA#$C1#$C2#$D2#$C1#$CE#$C5' '#$D3#$C9#$D3#$D4#$C5#$CD#$CF#$C0', '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$A6' '#$CE#$C5' '#$D7#$A6#$C4#$C4#$C1#$A4#$D4#$D8#$D3#$D1'',
        (PhysKey(kF1, modSuper) = 0) and (PhysKey(Ord('e'), modSuper) = 0) and (PhysKey(kUp, modSuper) = 0) and
        (PhysKey(Ord('e'), modSuper or modCtrl) = 0));
  begin
    FillChar(AppWm, SizeOf(AppWm), 0);
    WmInit(AppWm, 480, 270);
    WmAppSetMenuName(AppWm, 4, 0, #$E6#$C1#$CA#$CC'');
    WmAppAddItem(AppWm, 4, 0, #$FA#$C2#$C5#$D2#$C5#$C7#$D4#$C9'', 'Ctrl+S', 100 + 32);
    WmAppAddItem(AppWm, 4, 0, #$F7#$A6#$C4#$CB#$D2#$C9#$D4#$C9'', 'Ctrl+O', 100 + 31);
    WmAppAddItem(AppWm, 4, 0, #$FA#$C2#$A6#$D2#$CB#$C1'', 'Alt+F9', 100 + 99);
    WmAppAddItem(AppWm, 4, 0, #$F3#$D7#$CF#$A4'', 'Ctrl+K', 100 + 98);
    WmAppAddItem(AppWm, 4, 0, #$E4#$C1#$CC#$A6'', 'F3', MiDisabled);
    Check(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1': '#$DA#$C1#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$C5' '#$D3#$D0#$CF#$CC#$D5#$DE#$C5#$CE#$CE#$D1' '#$D7#$C9#$CB#$CF#$CE#$D5#$A4' '#$D0#$D5#$CE#$CB#$D4' '#$CD#$C5#$CE#$C0'',
          (WmAppKeyCommand(AppWm, 4, Ord('s'), modCtrl) = 32) and (WmAppKeyCommand(AppWm, 4, Ord('o'), modCtrl) = 31));
    Check(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1': '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C9#$CA' '#$D0#$D5#$CE#$CB#$D4' '#$A6#$DA' '#$DA#$C1#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$C9#$CD' '#$D3#$D0#$CF#$CC#$D5#$DE#$C5#$CE#$CE#$D1#$CD': '#$CB#$CC#$C1#$D7#$A6#$DB#$C1' '#$DA#$C1#$C2#$C9#$D2#$C1#$A4#$D4#$D8#$D3#$D1' (-2)', WmAppKeyCommand(AppWm, 4, kF1 + 2, 0) = -2);
    Check(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1': '#$CE#$C5#$DA#$C1#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$C5' '#$D3#$D0#$CF#$CC#$D5#$DE#$C5#$CE#$CE#$D1' '#$D0#$D5#$CE#$CB#$D4' '#$CE#$C5' '#$D7#$C9#$CB#$CF#$CE#$D5#$A4' ('#$D7#$CC#$C1#$D3#$CE#$C9#$C8' '#$D3#$C8#$C5#$CD' '#$CE#$C5#$CD#$C1#$A4')',
          (WmAppKeyCommand(AppWm, 4, kF1 + 8, modAlt) = -1) and (WmAppKeyCommand(AppWm, 4, Ord('k'), modCtrl) = -1) and
          (WmAppKeyCommand(AppWm, 4, Ord('p'), modCtrl) = -1) and (WmAppKeyCommand(AppWm, 5, Ord('s'), modCtrl) = -1));
  end;
  Check(#$CB#$CC#$C1#$D7#$A6#$DB#$A6': '#$A6#$CD#$C5#$CE#$C1' '#$D2#$CF#$DA#$C4#$A6#$CC#$CF#$D7#$C9#$C8' '#$DA#$CE#$C1#$CB#$A6#$D7' '#$D5' '#$D6#$D5#$D2#$CE#$C1#$CC#$A6'',
        (BindingText(kSlash, 0) = 'slash') and ParseBinding('ctrl+comma', GK, GM) and (GK = kComma) and (GM = modCtrl));
  SurfInit(GSurf, 40, 10);
  Check(#$D0#$D2#$CF#$D4#$CF#$CB#$CF#$CC': '#$D2#$CF#$DA#$CD#$A6#$D2' '#$D3#$A6#$D4#$CB#$C9'', SurfApply(GSurf, 'S 30 8') and (GSurf.Grid.Cols = 30) and (GSurf.Grid.Rows = 8));
  Check(#$D0#$D2#$CF#$D4#$CF#$CB#$CF#$CC': '#$D2#$CF#$DA#$CD#$A6#$D2' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', (not SurfApply(GSurf, 'S 0 8')) and (not SurfApply(GSurf, 'S 81 8')) and (GSurf.Errors = 2));
  Check(#$D0#$D2#$CF#$D4#$CF#$CB#$CF#$CC': '#$D2#$D1#$C4#$CF#$CB' '#$CB#$CC#$A6#$D4#$C9#$CE#$CF#$CB'', SurfApply(GSurf, 'R 1 2 3 41:0 2554:1 44F:8') and
        (GSurf.Grid.Cell[1 * GridColsMax + 2].Ch = $41) and (GSurf.Grid.Cell[1 * GridColsMax + 3].Ch = $2554) and
        (GSurf.Grid.Cell[1 * GridColsMax + 3].Attr = 1) and (GSurf.Grid.Cell[1 * GridColsMax + 4].Ch = $44F) and
        (GSurf.Grid.Cell[1 * GridColsMax + 4].Attr = 8));
  Check(#$D0#$D2#$CF#$D4#$CF#$CB#$CF#$CC': '#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$C9' '#$D0#$CF#$DA#$C1' '#$D2#$D1#$C4#$CB#$CF#$CD' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF' '#$CA' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D0#$C9#$DB#$D5#$D4#$D8'', (not SurfApply(GSurf, 'R 1 28 5 41:0 41:0 41:0 41:0 41:0')) and
        (GSurf.Grid.Cell[1 * GridColsMax + 28].Ch = 32));
  Check(#$D0#$D2#$CF#$D4#$CF#$CB#$CF#$CC': '#$DA#$A6#$D0#$D3#$CF#$D7#$C1#$CE#$C1' '#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$C1'', (not SurfApply(GSurf, 'R 0 0 1 zz:0')) and (not SurfApply(GSurf, 'R 0 0 1 41')));
  Check(#$D0#$D2#$CF#$D4#$CF#$CB#$CF#$CC': '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$CA' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$CC#$A6#$DE#$C1#$D4#$D8#$D3#$D1' '#$D1#$CB' '#$D0#$CF#$CD#$C9#$CC#$CB#$C9'', (not SurfApply(GSurf, 'ZZZ 1')) and (not SurfApply(GSurf, '')));
  Check(#$D0#$D2#$CF#$D4#$CF#$CB#$CF#$CC': '#$CE#$C1#$DA#$D7#$C1' '#$D7#$A6#$CB#$CE#$C1' '#$DA' '#$D0#$D2#$CF#$C2#$A6#$CC#$C1#$CD#$C9' '#$CA' '#$CC#$A6#$D4#$C5#$D2#$C1#$CD#$C9'', SurfApply(GSurf, 'T '#$E2#$C5#$DA' '#$CE#$C1#$DA#$D7#$C9' 1 - fp') and (GSurf.Title = #$E2#$C5#$DA' '#$CE#$C1#$DA#$D7#$C9' 1 - fp'));
  Check(#$D0#$D2#$CF#$D4#$CF#$CB#$CF#$CC': '#$CB#$D5#$D2#$D3#$CF#$D2'', SurfApply(GSurf, 'P 5 3 1') and (GSurf.CurX = 5) and (GSurf.CurY = 3) and GSurf.CurVisible);
  Check(#$D0#$D2#$CF#$D4#$CF#$CB#$CF#$CC': '#$CB#$C1#$C4#$D2' '#$A6' '#$DA#$C1#$CB#$D2#$C9#$D4#$D4#$D1'', SurfApply(GSurf, 'F') and GSurf.Dirty and SurfApply(GSurf, 'Q') and GSurf.CloseRequested);
  { меню }
  Ok := SurfApply(GSurf, 'MB') and SurfApply(GSurf, 'MT 0 '#$E6#$C1#$CA#$CC'') and SurfApply(GSurf, 'MT 1 '#$F0#$D2#$C1#$D7#$CB#$C1'') and
        SurfApply(GSurf, 'MI 0 1 F3' + #9 + #$F7#$A6#$C4#$CB#$D2#$C9#$D4#$C9'') and SurfApply(GSurf, 'MI 0 - ' + #9) and
        SurfApply(GSurf, 'MI 0 2 Alt+X' + #9 + #$F7#$C9#$C8#$A6#$C4'') and SurfApply(GSurf, 'MI 1 x Ctrl+Z' + #9 + #$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9'') and
        SurfApply(GSurf, 'ME');
  Check(#$D0#$D2#$CF#$D4#$CF#$CB#$CF#$CC': '#$CD#$C5#$CE#$C0' '#$CF#$D0#$C9#$D3#$C1#$CE#$CF'', Ok and GSurf.MenuReady and (GSurf.Menu.MenuName[0] = #$E6#$C1#$CA#$CC'') and (GSurf.Menu.MenuCount[0] = 3));
  Check(#$D0#$D2#$CF#$D4#$CF#$CB#$CF#$CC': '#$C4#$A6#$A7' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$DA#$D3#$D5#$CE#$D5#$D4#$A6' '#$CE#$C1' CmdAppBase, '#$D3#$CC#$D5#$D6#$C2#$CF#$D7#$A6' '#$D0#$D5#$CE#$CB#$D4#$C9' '#$CF#$D3#$CF#$C2#$CC#$C9#$D7#$A6'',
        (GSurf.Menu.MenuItems[0, 0].Cmd = CmdAppBase + 1) and (GSurf.Menu.MenuItems[0, 0].Text = #$F7#$A6#$C4#$CB#$D2#$C9#$D4#$C9'') and
        (GSurf.Menu.MenuItems[0, 0].Hint = 'F3') and (GSurf.Menu.MenuItems[0, 1].Cmd = MiSeparator) and
        (GSurf.Menu.MenuItems[0, 2].Cmd = CmdAppBase + 2) and (GSurf.Menu.MenuItems[1, 0].Cmd = MiDisabled));
  Check(#$D0#$D2#$CF#$D4#$CF#$CB#$CF#$CC': '#$D0#$D5#$CE#$CB#$D4' '#$C2#$C5#$DA' '#$D4#$C1#$C2#$D5#$CC#$D1#$C3#$A6#$A7' '#$CA' '#$DA#$C1#$CE#$C1#$C4#$D4#$CF' '#$C2#$C1#$C7#$C1#$D4#$CF' '#$D0#$D5#$CE#$CB#$D4#$A6#$D7' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'',
        (not SurfApply(GSurf, 'MI 0 1 '#$F7#$A6#$C4#$CB#$D2#$C9#$D4#$C9'')) and (not SurfApply(GSurf, 'MI 10 1 a' + #9 + 'b')));
  SurfApply(GSurf, 'MB');
  Check(#$D0#$D2#$CF#$D4#$CF#$CB#$CF#$CC': MB '#$DA#$C1#$C2#$D5#$D7#$C1#$A4' '#$D3#$D4#$C1#$D2#$C5' '#$CD#$C5#$CE#$C0'', (GSurf.Menu.MenuCount[0] = 0) and (GSurf.Menu.MenuName[0] = '') and (not GSurf.MenuReady));
  Check(#$D0#$D2#$CF#$D4#$CF#$CB#$CF#$CC': '#$D2#$D1#$C4#$CB#$C9' '#$CF#$C2#$CF#$CC#$CF#$CE#$CB#$C1' -> '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1'',
        (EvKey(7) = 'K 7') and (EvMouse(3, 4, 1) = 'X 3 4 1') and (EvCommand(2) = 'C 2') and (EvSize(80, 25) = 'Z 80 25') and
        (EvClose = 'Q') and (MsgSize(40, 10) = 'S 40 10') and (MsgFlush = 'F'));
  Cells[0].Ch := $2554; Cells[0].Attr := 0;
  Cells[1].Ch := $41; Cells[1].Attr := 9;
  Cells[2].Ch := $2550; Cells[2].Attr := 1;
  Check(#$D0#$D2#$CF#$D4#$CF#$CB#$CF#$CC': '#$D2#$D1#$C4#$CF#$CB' '#$CB#$CC#$A6#$D4#$C9#$CE#$CF#$CB' '#$CB#$CF#$C4#$D5#$A4#$D4#$D8#$D3#$D1' '#$CA' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1' '#$CE#$C1#$DA#$C1#$C4'',
        MsgCells(2, 1, Cells) = 'R 2 1 3 2554:0 41:9 2550:1');
  SurfInit(GSurf, 40, 10);
  Check(#$D0#$D2#$CF#$D4#$CF#$CB#$CF#$CC': '#$CB#$CF#$C4#$CF#$D7#$C1#$CE#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', SurfApply(GSurf, MsgCells(2, 1, Cells)) and (GSurf.Grid.Cell[2 * GridColsMax + 2].Attr = 9));

  { в╕кно програми: с╕тка в кадр╕, меню зам╕ню╓ться на меню активно╖ програми }
  GridInit(GCells, 12, 4);
  GridText(GCells, 0, 0, #$F0#$D2#$C9#$D7#$A6#$D4', fp!', 0);
  GridPut(GCells, 0, 3, $2554, 0);
  ShowMode := True;
  BuildShowcase(Wm, F);
  Check(#$D0#$CF#$D7#$C5#$D2#$C8#$CE#$D1': '#$D7#$A6#$CB#$CE#$CF' '#$DA' '#$D3#$A6#$D4#$CB#$CF#$C0' '#$C4#$CF#$C4#$C1#$CE#$CF' '#$CA' '#$CD#$C1#$A4' '#$D2#$CF#$DA#$CD#$A6#$D2' '#$D3#$A6#$D4#$CB#$C9'',
        WmAddSurface(Wm, 20, 30, @GCells, 'fp', 4) and (Wm.Win[Wm.Count - 1].Kind = 6) and
        (Wm.Win[Wm.Count - 1].W = 12 * CellW + 2) and (Wm.Win[Wm.Count - 1].H = TitleH + 4 * CellH + 1));
  RgnClear(D);
  GSurf.Menu.MenuName[0] := #$E6#$C1#$CA#$CC'';
  GSurf.Menu.MenuCount[0] := 1;
  GSurf.Menu.MenuItems[0, 0].Text := #$F7#$C9#$C8#$A6#$C4'';
  GSurf.Menu.MenuItems[0, 0].Hint := 'Alt+X';
  GSurf.Menu.MenuItems[0, 0].Cmd := CmdAppBase + 9;
  WmAppReplaceMenu(Wm, 4, GSurf.Menu, D);
  Check(#$D0#$CF#$D7#$C5#$D2#$C8#$CE#$D1': '#$CD#$C5#$CE#$C0' '#$D0#$A6#$C4#$D3#$D4#$C1#$D7#$CC#$C5#$CE#$C5' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$A6', '#$C1' '#$D3#$D4#$D2#$A6#$DE#$CB#$C1' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$CA#$CF#$C7#$CF', '#$C2#$CF' '#$D7#$A6#$CB#$CE#$CF' '#$C1#$CB#$D4#$C9#$D7#$CE#$C5'',
        (Wm.MenuApp = 4) and (Wm.MenuName[0] = #$E6#$C1#$CA#$CC'') and (Wm.MenuCount[0] = 1) and (Wm.MenuItems[0, 0].Cmd = CmdAppBase + 9));
  Check(#$D0#$CF#$D7#$C5#$D2#$C8#$CE#$D1': '#$D3#$D4#$D2#$A6#$DE#$CB#$D5' '#$D0#$CF#$DA#$CE#$C1#$DE#$C5#$CE#$CF' '#$CE#$C1' '#$D0#$C5#$D2#$C5#$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1'', not RgnIsEmpty(D));
  WmMenuReload(Wm);
  FrameInit(F, Wm.ScreenW, Wm.ScreenH);
  WmPaintAll(Wm, F);
  FrameInit(G, Wm.ScreenW, Wm.ScreenH);
  WmPaintReference(Wm, G);
  Check(#$D0#$CF#$D7#$C5#$D2#$C8#$CE#$D1': '#$D2#$C5#$C7#$A6#$CF#$CE#$C1#$CC#$D8#$CE#$C5' '#$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1' == '#$D0#$CF#$D7#$CE#$C5', '#$D5' '#$CB#$C1#$C4#$D2#$A6' '#$A4' '#$DE#$CF#$D2#$CE#$A6' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6' '#$D3#$A6#$D4#$CB#$C9'', SameFrames(F, G));
  
  ShowMode := False;
end;

procedure TextSelfTest;
var
  F, G: TFrame;
  Pos, K, W1, W2: LongInt;
  Ok: Boolean;
  S, T: string;
const
  Alphabet = #$E1#$E2#$F7#$E7#$BD#$E4#$E5#$B4#$F6#$FA#$E9#$B6#$B7#$EA#$EB#$EC#$ED#$EE#$EF#$F0#$F2#$F3#$F4#$F5#$E6#$E8#$E3#$FE#$FB#$FD#$F8#$E0#$F1#$C1#$C2#$D7#$C7#$AD#$C4#$C5#$A4#$D6#$DA#$C9#$A6#$A7#$CA#$CB#$CC#$CD#$CE#$CF#$D0#$D2#$D3#$D4#$D5#$C6#$C8#$C3#$DE#$DB#$DD#$D8#$C0#$D1'';
begin
  { ус╕ 33 л╕тери укра╖нсько╖ абетки, велик╕ й мал╕, мають малюнок }
  Ok := True;
  Pos := 1;
  K := 0;
  while Pos <= Length(Alphabet) do
  begin
    Ok := Ok and HasGlyph(NextCodePoint(Alphabet, Pos));
    Inc(K);
  end;
  Check(#$D5#$D3#$A6' 66 '#$CC#$A6#$D4#$C5#$D2' '#$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$CF#$A7' '#$C1#$C2#$C5#$D4#$CB#$C9' '#$A4' '#$D7' '#$DB#$D2#$C9#$C6#$D4#$A6'', Ok and (K = 66));
  Check(#$C1#$D0#$CF#$D3#$D4#$D2#$CF#$C6' ('#$D4#$D2#$C9' '#$CE#$C1#$D0#$C9#$D3#$C1#$CE#$CE#$D1'), '#$AD' '#$A6' '#$BD' '#$CD#$C1#$CC#$C0#$C0#$D4#$D8#$D3#$D1'',
        HasGlyph($27) and HasGlyph($2019) and HasGlyph($2BC) and HasGlyph($491) and HasGlyph($490));
  Check(#$CC#$C1#$D4#$C9#$CE#$C9#$C3#$D1' '#$CA' '#$C3#$C9#$C6#$D2#$C9' '#$A4'', HasGlyph(Ord('Q')) and HasGlyph(Ord('g')) and HasGlyph(Ord('0')) and HasGlyph(Ord('9')));
  Check(#$CC#$A6#$D4#$C5#$D2#$C9' '#$DE#$D5#$D6#$C9#$C8' '#$C1#$C2#$C5#$D4#$CF#$CB' '#$CE#$C5#$CD#$C1#$A4' ('#$A4' '#$DA#$C1#$CD#$A6#$CE#$C1')', (not HasGlyph($0436 + $1000)) and (GlyphW($4E2D) = GlyphW($FFFD)));

  { UTF-8: двобайтов╕ л╕тери читаються ц╕лими, з╕псоване да╓ зам╕ну й не зациклю╓ться }
  Pos := 1;
  Check(#$B7' '#$D2#$CF#$DA#$C2#$C9#$D2#$C1#$A4#$D4#$D8#$D3#$D1' '#$C3#$A6#$CC#$CF#$C0'', (NextCodePoint(#$B7'', Pos) = $407) and (Pos = 3));
  Pos := 1;
  Check(#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$C9#$CA' '#$C4#$D7#$CF#$C2#$C1#$CA#$D4#$CF#$D7#$C9#$CA' '#$D3#$C9#$CD#$D7#$CF#$CC' '#$C4#$C1#$A4' '#$DA#$C1#$CD#$A6#$CE#$D5'', (NextCodePoint(#$D0, Pos) = $FFFD) and (Pos = 2));
  Pos := 1;
  Check(#$DA#$C1#$CA#$D7#$C9#$CA' '#$C2#$C1#$CA#$D4' '#$D0#$D2#$CF#$C4#$CF#$D7#$D6#$C5#$CE#$CE#$D1' '#$C4#$C1#$A4' '#$DA#$C1#$CD#$A6#$CE#$D5'', (NextCodePoint(#$80, Pos) = $FFFD) and (Pos = 2));
  Pos := 1;
  Check(#$CE#$C1#$C4#$CD#$A6#$D2#$CE#$C5' '#$CB#$CF#$C4#$D5#$D7#$C1#$CE#$CE#$D1' "/" '#$C4#$C1#$A4' '#$DA#$C1#$CD#$A6#$CE#$D5'', NextCodePoint(#$C0#$AF, Pos) = $FFFD);
  Pos := 1;
  Check(#$D3#$D5#$D2#$CF#$C7#$C1#$D4' '#$C4#$C1#$A4' '#$DA#$C1#$CD#$A6#$CE#$D5'', NextCodePoint(#$ED#$A0#$80, Pos) = $FFFD);
  S := #$C1'' + #$FF + #$C2'';
  Check(#$DA#$A6#$D0#$D3#$CF#$D7#$C1#$CE#$C9#$CA' '#$C2#$C1#$CA#$D4' '#$D0#$CF#$D3#$C5#$D2#$C5#$C4' '#$D2#$D1#$C4#$CB#$C1' '#$CE#$C5' '#$CC#$C1#$CD#$C1#$A4' '#$D2#$C5#$DB#$D4#$D5'', TextWidth(S) = GlyphW($430) + GlyphW($FFFD) + GlyphW($431) + 2 * GlyphGap);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$CD#$C1#$A4' '#$CE#$D5#$CC#$D8#$CF#$D7#$D5' '#$DB#$C9#$D2#$C9#$CE#$D5'', TextWidth('') = 0);

  { ширини й малювання }
  Check(#$DB#$C9#$D2#$C9#$CE#$C1' '#$D2#$D1#$C4#$CB#$C1' '#$C3#$C5' '#$D3#$D5#$CD#$C1' '#$CC#$A6#$D4#$C5#$D2' '#$A6' '#$D0#$D2#$CF#$CD#$A6#$D6#$CB#$A6#$D7'', TextWidth(#$F7#$C9#$DB#$CE#$D1'') = TextWidth(#$F7#$C9#$DB'') + GlyphGap + TextWidth(#$CE#$D1''));
  Check(#$A6' '#$D7#$D5#$D6#$DE#$C1' '#$DA#$C1' '#$CD' ('#$DB#$D2#$C9#$C6#$D4' '#$D0#$D2#$CF#$D0#$CF#$D2#$C3#$A6#$CA#$CE#$C9#$CA')', GlyphW($456) < GlyphW($43C));
  FrameInit(F, 40, 12);
  FillRect(F, 0, 0, 40, 12, PatWhite);
  W1 := DrawText(F, 2, 1, #$E6#$C1#$CA#$CC'', True);
  Check('DrawText '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$CB#$A6#$CE#$C5#$C3#$D8' '#$D4#$C5#$CB#$D3#$D4#$D5'', W1 = 2 + TextWidth(#$E6#$C1#$CA#$CC''));
  Ok := False;
  for K := 0 to 39 do
    if FrameGet(F, K, 4) then Ok := True;
  Check(#$D4#$C5#$CB#$D3#$D4' '#$D3#$D0#$D2#$C1#$D7#$C4#$A6' '#$DA#$C1#$CC#$C9#$DB#$C9#$D7' '#$DE#$CF#$D2#$CE#$A6' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6'', Ok);
  FrameInit(G, 40, 12);
  FillRect(G, 0, 0, 40, 12, PatWhite);
  DrawText(G, 2, 1, #$E6#$C1#$CA#$CC'', True);
  Check(#$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1' '#$C4#$C5#$D4#$C5#$D2#$CD#$A6#$CE#$CF#$D7#$C1#$CE#$C5'', SameFrames(F, G));
  DrawText(G, 2, 1, #$E6#$C1#$CA#$CC'', False);
  FrameInit(F, 40, 12);
  FillRect(F, 0, 0, 40, 12, PatWhite);
  Check(#$C2#$A6#$CC#$C9#$CA' '#$D4#$C5#$CB#$D3#$D4' '#$D3#$D4#$C9#$D2#$C1#$A4' '#$DE#$CF#$D2#$CE#$C9#$CA'', SameFrames(G, F));
  { кл╕п: л╕тери за межею кадру н╕чого не псують }
  FrameInit(F, 10, 10);
  DrawText(F, -20, -3, #$F7#$C9#$DB#$CE#$C5#$D7#$C9#$CA'', True);
  DrawText(F, 7, 8, #$F7#$C9#$DB#$CE#$C5#$D7#$C9#$CA'', True);
  { якщо малювання за межею кадру пише в чужу пам'ять, самоперев╕рка впаде тут }

  { притемнений текст (вимкнен╕ пункти меню) лиша╓ться читабельним: не р╕дший за 70% ╕ не повний }
  FrameInit(F, 80, 12);
  FillRect(F, 0, 0, 80, 12, PatWhite);
  DrawText(F, 2, 1, #$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9'', True);
  FrameInit(G, 80, 12);
  FillRect(G, 0, 0, 80, 12, PatWhite);
  DrawTextDim(G, 2, 1, #$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9'');
  W1 := 0;
  W2 := 0;
  for K := 0 to 79 do
    for Pos := 0 to 11 do
    begin
      if FrameGet(F, K, Pos) then Inc(W1);
      if FrameGet(G, K, Pos) then Inc(W2);
    end;
  Check(#$D0#$D2#$C9#$D4#$C5#$CD#$CE#$C5#$CE#$C9#$CA' '#$D4#$C5#$CB#$D3#$D4' '#$CD#$C1#$A4' 70..95% '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7' '#$DA#$D7#$C9#$DE#$C1#$CA#$CE#$CF#$C7#$CF'', (W2 * 100 >= W1 * 70) and (W2 * 100 <= W1 * 95));

  { обр╕зання }
  T := FitText(#$EE#$CF#$D4#$C1#$D4#$CB#$C9'', 1000);
  Check(#$CB#$CF#$D2#$CF#$D4#$CB#$C9#$CA' '#$D4#$C5#$CB#$D3#$D4' '#$CE#$C5' '#$CF#$C2#$D2#$A6#$DA#$C1#$A4#$D4#$D8#$D3#$D1'', T = #$EE#$CF#$D4#$C1#$D4#$CB#$C9'');
  T := FitText(#$E4#$D5#$D6#$C5' '#$C4#$CF#$D7#$C7#$C1' '#$CE#$C1#$DA#$D7#$C1' '#$D7#$A6#$CB#$CE#$C1'', 40);
  Check(#$C4#$CF#$D7#$C7#$C9#$CA' '#$D4#$C5#$CB#$D3#$D4' '#$CF#$C2#$D2#$A6#$DA#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D4#$D2#$D8#$CF#$CD#$C1' '#$CB#$D2#$C1#$D0#$CB#$C1#$CD#$C9'', (T <> '') and (Copy(T, Length(T) - 2, 3) = '...') and (TextWidth(T) <= 40));
  Check(#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$C9#$CA' '#$D4#$C5#$CB#$D3#$D4' '#$CE#$C5' '#$CC#$C1#$CD#$C1#$A4' '#$CC#$A6#$D4#$C5#$D2#$D5' '#$CE#$C1#$D7#$D0#$A6#$CC'', TextWidth(FitText(#$B7#$D6#$C1#$CB' '#$D5' '#$D4#$D5#$CD#$C1#$CE#$A6'', 30)) <= 30);
  Check(#$C4#$D5#$D6#$C5' '#$CD#$C1#$CC#$CF' '#$CD#$A6#$D3#$C3#$D1' '#$C4#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB'', FitText(#$F7#$C9#$DB#$CE#$D1'', 3) = '');
end;

procedure M3SelfTest;
var
  Wm: TWm;
  Final: TFrame;
  Reg: TCmdRegistry;
  Key, Mods: LongInt;
begin
  Check('super '#$D2#$CF#$DA#$C2#$C9#$D2#$C1#$A4#$D4#$D8#$D3#$D1' '#$D1#$CB' '#$CB#$CC#$C1#$D7#$A6#$DB#$C1'', ParseBinding('super', Key, Mods) and (Key = kSuper) and (Mods = 0));
  Check('Linux: Meta '#$C3#$C5' super', (LinuxKeyToKey(125) = kSuper) and (LinuxKeyToKey(126) = kSuper));
  RegInit(Reg);
  RegisterStandard(Reg);
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C1' dock '#$DA#$C1#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$D7#$C1#$CE#$C1' '#$CE#$C1' super', RegFind(Reg, kSuper, 0) >= 0);
  Check(#$CE#$C5#$D3#$D4#$C1#$CE#$C4#$C1#$D2#$D4#$CE#$C1' '#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$CE#$C5' '#$C2#$C5#$D2#$C5' super', RegisterCommand(Reg, 'launcher', 'super') <> '');
  RegInit(Reg);
  Check('quit '#$DA' '#$A6#$CE#$DB#$CF#$C0' '#$CB#$CC#$C1#$D7#$A6#$DB#$C5#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', RegisterCommand(Reg, 'quit', 'ctrl+x') <> '');
  Check('ctrl+q '#$D7#$A6#$CC#$D8#$CE#$C1' '#$C4#$CC#$D1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD'', RegisterCommand(Reg, 'my-exit', 'ctrl+q') = '');
  RegInit(Reg);
  RegisterStandard(Reg);
  Check('quit '#$CE#$C5' '#$CD#$C1#$A4' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6' '#$D7' '#$D2#$C5#$A4#$D3#$D4#$D2#$A6'', RegFind(Reg, Ord('q'), modCtrl) < 0);
  RegInit(Reg);
  Check('quit '#$CE#$C5' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' '#$D6#$CF#$C4#$CE#$CF#$A7' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6'', RegisterCommand(Reg, 'quit', 'ctrl+q') <> '');
  Check('dock '#$DA' '#$A6#$CE#$DB#$CF#$C0' '#$CB#$CC#$C1#$D7#$A6#$DB#$C5#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', RegisterCommand(Reg, 'dock', 'ctrl+d') <> '');

  RunScript(#$DA#$C7#$CF#$D2#$D4#$C1#$CE#$CE#$D1' '#$CB#$CE#$CF#$D0#$CB#$CF#$C0'', ['m 42 48', 'd', 'u'], Wm, Final);
  Check(#$D0#$C5#$D2#$C5#$C4#$CE#$A4' '#$D7#$A6#$CB#$CE#$CF' '#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$CF' '#$CA' '#$D0#$A6#$DB#$CC#$CF' '#$D7#$CE#$C9#$DA'',
        (Wm.Count = 3) and Wm.Win[0].Minimized and (Wm.Win[0].Id = 3) and (ActiveTop(Wm) = 2) and (Wm.Win[2].X = 40));
  RunScript(#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$C9' '#$C4#$D7#$C1' '#$D7#$A6#$CB#$CE#$C1'', ['m 42 48', 'd', 'u', 'm 72 32', 'd', 'u'], Wm, Final);
  Check(#$C4#$D7#$C1' '#$D7#$A6#$CB#$CE#$C1' '#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$CF', '#$C1#$CB#$D4#$C9#$D7#$CE#$C5' '#$DA#$C1#$C4#$CE#$A4'',
        Wm.Win[0].Minimized and Wm.Win[1].Minimized and (not Wm.Win[2].Minimized) and (Wm.Win[2].X = 8));
  RunScript(#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$C9' '#$D7#$D3#$A6'', ['m 42 48', 'd', 'u', 'm 72 32', 'd', 'u', 'm 36 20', 'd', 'u'], Wm, Final);
  Check(#$D5#$D3#$A6' '#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$A6', '#$C1#$CB#$D4#$C9#$D7#$CE#$CF#$C7#$CF' '#$CE#$C5#$CD#$C1#$A4'', (ActiveTop(Wm) = -1) and (Wm.Count = 3));
  RunScript(#$CB#$CC#$C1#$D7#$A6#$DB#$A6' '#$C2#$C5#$DA' '#$D7#$C9#$C4#$C9#$CD#$C9#$C8' '#$D7#$A6#$CB#$CF#$CE'',
    ['m 42 48', 'd', 'u', 'm 72 32', 'd', 'u', 'm 36 20', 'd', 'u', 'k alt+f4', 'k super+up', 'k alt+tab', 'm 50 50', 'd', 'u'],
    Wm, Final);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$C5#$CB#$D2#$C1#$CE' '#$A6#$DA' '#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$C9#$CD#$C9' '#$D0#$C5#$D2#$C5#$D6#$C9#$D7#$C1#$A4' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6' '#$CA' '#$CB#$CC#$A6#$CB#$C9'', (Wm.Count = 3) and (ActiveTop(Wm) = -1));
  RunScript('alt+tab '#$CF#$C2#$CD#$C9#$CE#$C1#$A4' '#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$A6'', ['m 42 48', 'd', 'u', 'k alt+tab'], Wm, Final);
  Check(#$CE#$C1#$D3#$D4#$D5#$D0#$CE#$C9#$CD' '#$D3#$D4#$C1#$CC#$CF' '#$D7#$C9#$C4#$C9#$CD#$C5' '#$D7#$A6#$CB#$CE#$CF'', (Wm.Win[0].Id = 3) and (Wm.Win[2].Id = 1));

  RunScript('super '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4' '#$C4#$CF#$CB'', ['k super'], Wm, Final);
  Check(#$C4#$CF#$CB' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$C9#$CA'', Wm.DockOpen);
  RunScript('super '#$C4#$D7#$A6#$DE#$A6' '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$A4' '#$C4#$CF#$CB'', ['k super', 'k super'], Wm, Final);
  Check(#$C4#$CF#$CB' '#$DA#$C1#$CB#$D2#$C9#$D4#$C9#$CA'', not Wm.DockOpen);
  RunScript(#$C4#$CF#$CB' '#$CE#$C1#$C4' '#$D7#$A6#$CB#$CE#$C1#$CD#$C9'', ['k super', 'm 30 47', 'd', 'm 30 70', 'm 30 62', 'u'], Wm, Final);
  Check(#$D7#$A6#$CB#$CE#$CF' '#$D4#$D1#$C7#$CE#$C5#$D4#$D8#$D3#$D1' '#$D0#$A6#$C4' '#$C4#$CF#$CB'', Wm.DockOpen and (Wm.Win[2].Y > 44));
  RunScript(#$C4#$CF#$CB' '#$DA#$C1#$C2#$C9#$D2#$C1#$A4' '#$CB#$CC#$A6#$CB#$C9'', ['k super', 'm 60 72', 'd', 'u', 'm 20 67', 'd', 'u'], Wm, Final);
  Check(#$CB#$CC#$A6#$CB' '#$D5' '#$C4#$CF#$CB#$D5' '#$D0#$CF#$DA#$C1' '#$D0#$CC#$C9#$D4#$CB#$C1#$CD#$C9' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C9#$D7'', (Wm.Count = 3) and (Wm.Win[2].X = 22));
  RunScript(#$CB#$CC#$A6#$CB' '#$D0#$CF' '#$D0#$CC#$C9#$D4#$C3#$A6' '#$D0#$A6#$C4#$CE#$A6#$CD#$C1#$A4' '#$D7#$A6#$CB#$CE#$CF'', ['k super', 'm 10 72', 'd', 'u'], Wm, Final);
  Check(#$D7#$A6#$CB#$CE#$CF' '#$DA' '#$D0#$C5#$D2#$DB#$CF#$A7' '#$D0#$CC#$C9#$D4#$CB#$C9' '#$D3#$D4#$C1#$CC#$CF' '#$D0#$C5#$D2#$C5#$C4#$CE#$A6#$CD'', Wm.Win[2].Id = 1);
  RunScript(#$CB#$CC#$A6#$CB' '#$D0#$CF' '#$D0#$CC#$C9#$D4#$C3#$A6' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$C5'', ['m 42 48', 'd', 'u', 'k super', 'm 38 72', 'd', 'u'], Wm, Final);
  Check(#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$C5' '#$D0#$CF#$D7#$C5#$D2#$CE#$D5#$CC#$CF#$D3#$D8' '#$D5#$C7#$CF#$D2#$D5'', (not Wm.Win[2].Minimized) and (Wm.Win[2].Id = 3) and (Wm.Win[2].X = 22));
  RunScript(#$C4#$CF#$CB' '#$DA' '#$D5#$D3#$A6#$CD#$C1' '#$D3#$D4#$C1#$CE#$C1#$CD#$C9'',
    ['m 42 48', 'd', 'u', 'm 72 32', 'd', 'u', 'k super', 'm 10 72', 'd', 'u'], Wm, Final);
  Check(#$C4#$CF#$CB' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$C9#$CA', '#$CF#$C4#$CE#$C5' '#$D7#$A6#$CB#$CE#$CF' '#$D0#$CF#$D7#$C5#$D2#$CE#$C5#$CE#$CF'', Wm.DockOpen and (not Wm.Win[2].Minimized));
  RunScript(#$DA#$C7#$CF#$D2#$D4#$C1#$CE#$CE#$D1' '#$D2#$CF#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$CF#$C7#$CF' '#$DA' '#$D2#$D1#$C4#$CB#$C1' '#$CD#$C5#$CE#$C0'', ['k super+up', 'm 96 5', 'd', 'u'], Wm, Final);
  Check(#$D2#$CF#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$C5' '#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$CF', '#$CB#$CE#$CF#$D0#$CB#$C9' '#$D0#$A6#$DB#$CC#$C9' '#$DA#$A6' '#$D3#$D4#$D2#$A6#$DE#$CB#$C9'', Wm.Win[0].Minimized and Wm.Win[0].Maxed);
  RunScript(#$D0#$CF#$D7#$C5#$D2#$CE#$C5#$CE#$CE#$D1' '#$D2#$CF#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$CF#$C7#$CF' '#$DA' '#$C4#$CF#$CB#$C1'', ['k super+up', 'm 96 5', 'd', 'u', 'k super', 'm 38 72', 'd', 'u'], Wm, Final);
  Check(#$D2#$CF#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$C5' '#$D0#$CF#$D7#$C5#$D2#$CE#$D5#$CC#$CF#$D3#$D8' '#$D2#$CF#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$C9#$CD'', Wm.Win[2].Maxed and (not Wm.Win[2].Minimized));
  RunScript(#$DA#$C1#$CB#$D2#$C9#$D4#$D4#$D1' '#$C1#$CB#$D4#$C9#$D7#$CE#$CF#$C7#$CF' '#$DA' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$C9#$CD' '#$C4#$CF#$CB#$CF#$CD'', ['k super', 'k alt+f4', 'k alt+f4'], Wm, Final);
  Check(#$D7#$A6#$CB#$CE#$C1' '#$DA#$C1#$CB#$D2#$C9#$D7#$C1#$C0#$D4#$D8#$D3#$D1', '#$C4#$CF#$CB' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1'', (Wm.Count = 1) and Wm.DockOpen);
  RunScript(#$C4#$CF#$CB' '#$D3#$D0#$CC#$C9#$D7#$C1#$A4' '#$C2#$A6#$CC#$D1' '#$CE#$C9#$D6#$CE#$D8#$CF#$C7#$CF' '#$CB#$D2#$C1#$C0'', ['m 60 79'], Wm, Final);
  Check(#$CE#$C1#$D7#$C5#$C4#$C5#$CE#$CE#$D1' '#$D2#$CF#$DA#$CB#$D2#$C9#$CC#$CF' '#$C4#$CF#$CB' '#$C2#$C5#$DA' Super', Wm.DockOpen and Wm.DockHover and (not Wm.DockPinned));
  RunScript(#$C4#$CF#$CB' '#$D4#$D2#$C9#$CD#$C1#$A4#$D4#$D8#$D3#$D1', '#$D0#$CF#$CB#$C9' '#$D7#$CB#$C1#$DA#$A6#$D7#$CE#$C9#$CB' '#$D5' '#$CE#$D8#$CF#$CD#$D5'', ['m 60 79', 'm 60 70'], Wm, Final);
  Check(#$C4#$CF#$CB' '#$C4#$CF#$D3#$A6' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$C9#$CA'', Wm.DockOpen);
  RunScript(#$C4#$CF#$CB' '#$C8#$CF#$D7#$C1#$A4#$D4#$D8#$D3#$D1', '#$CB#$CF#$CC#$C9' '#$D7#$CB#$C1#$DA#$A6#$D7#$CE#$C9#$CB' '#$D0#$A6#$DB#$CF#$D7'', ['m 60 79', 'm 60 70', 'm 60 40'], Wm, Final);
  Check(#$C4#$CF#$CB' '#$D3#$C8#$CF#$D7#$C1#$D7#$D3#$D1'', not Wm.DockOpen);
  RunScript(#$DA#$C1#$CB#$D2#$A6#$D0#$CC#$C5#$CE#$C9#$CA' '#$C4#$CF#$CB' '#$CE#$C5' '#$C8#$CF#$D7#$C1#$A4#$D4#$D8#$D3#$D1'', ['k super', 'm 60 79', 'm 60 40'], Wm, Final);
  Check(#$DA#$C1#$CB#$D2#$A6#$D0#$CC#$C5#$CE#$C9#$CA' '#$C4#$CF#$CB' '#$CC#$C9#$DB#$C9#$D7#$D3#$D1'', Wm.DockOpen and Wm.DockPinned and (not Wm.DockHover));
  RunScript('Super '#$DA#$C1#$CB#$D2#$A6#$D0#$CC#$C0#$A4' '#$D3#$D0#$CC#$C9#$D7#$CC#$C9#$CA' '#$C4#$CF#$CB'', ['m 60 79', 'k super', 'm 60 40'], Wm, Final);
  Check(#$DA#$C1#$CB#$D2#$A6#$D0#$CC#$C5#$CE#$CE#$D1' '#$D7#$D4#$D2#$C9#$CD#$C1#$CC#$CF' '#$C4#$CF#$CB' '#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4#$D7#$C5#$C4#$C5#$CE#$CE#$D1'', Wm.DockOpen and Wm.DockPinned);
  RunScript(#$D7#$A6#$C4#$CB#$D2#$A6#$D0#$CC#$C5#$CE#$CE#$D1' '#$C8#$CF#$D7#$C1#$A4' '#$C4#$CF#$CB' '#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9'', ['k super', 'k super'], Wm, Final);
  Check(#$C4#$CF#$CB' '#$DA#$C1#$CB#$D2#$C9#$D4#$C9#$CA' '#$D0#$A6#$D3#$CC#$D1' '#$C4#$D7#$CF#$C8' Super', not Wm.DockOpen);
  RunScript(#$CB#$CC#$A6#$CB' '#$D0#$CF' '#$D0#$CC#$C9#$D4#$C3#$A6' '#$D3#$D0#$CC#$C9#$D7#$CC#$CF#$C7#$CF' '#$C4#$CF#$CB#$C1'', ['m 60 79', 'm 24 72', 'd', 'u'], Wm, Final);
  Check(#$D0#$CC#$C9#$D4#$CB#$C1' '#$D3#$D0#$CC#$C9#$D7#$CC#$CF#$C7#$CF' '#$C4#$CF#$CB#$C1' '#$D0#$D2#$C1#$C3#$C0#$A4'', (Wm.Win[2].Id = 2) and Wm.DockOpen);
  RunScript(#$D0#$C5#$D2#$C5#$D4#$D1#$C7#$D5#$D7#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$D2#$CF#$DA#$CB#$D2#$C9#$D7#$C1#$A4' '#$C4#$CF#$CB'', ['m 30 47', 'd', 'm 30 79', 'u'], Wm, Final);
  Check(#$C4#$CF#$CB' '#$CE#$C5' '#$D3#$D0#$CC#$C9#$D7#$C1#$D7' '#$D0#$A6#$C4' '#$DE#$C1#$D3' '#$D0#$C5#$D2#$C5#$D4#$D1#$C7#$D5#$D7#$C1#$CE#$CE#$D1'', not Wm.DockOpen);
  RunScript(#$DA#$CD#$A6#$DB#$C1#$CE#$C9#$CA' '#$D3#$C5#$C1#$CE#$D3' '#$C4#$CF#$CB#$C1'',
    ['m 42 48', 'd', 'u', 'k super', 'k alt+tab', 'm 18 72', 'd', 'u', 'k f10', 'k right', 'k esc',
     'm 72 32', 'd', 'u', 'm 38 72', 'd', 'u', 'k super', 'k super+up', 'k super+up'], Wm, Final);
  Check(#$DA#$CD#$A6#$DB#$C1#$CE#$C9#$CA' '#$D3#$C5#$C1#$CE#$D3' '#$DA#$C1#$D7#$C5#$D2#$DB#$C9#$D7#$D3#$D1'', (Wm.Count = 3) and (not Wm.DockOpen));
end;

{ Перев╕рка запуску програми без екрана: старту╓, чека╓ кадр, шле клав╕ш╕, друку╓ с╕тку. }
procedure AppCheck(const Path: string; const Keys: string);
var
  S: TSurface;
  P: TProc;
  L, Err, Tok: string;
  T, R, C, K, J: LongInt;
  Cell: TCell;
  Line: string;
  Sent: Boolean;
  Code2: LongInt;

  procedure Pump(Ms: LongInt);
  var
    W: LongInt;
  begin
    for W := 1 to Ms div 20 do
    begin
      while ProcLine(P, L) do
        SurfApply(S, L);
      Sleep(20);
    end;
  end;
begin
  SurfInit(S, 66, 24);
  Err := ProcStart(P, Path, 66, 24);
  if Err <> '' then
  begin
    WriteLn(Err);
    Halt(1);
  end;
  Pump(2500);
  J := 1;
  while J <= Length(Keys) do
  begin
    Tok := '';
    while (J <= Length(Keys)) and (Keys[J] <> ',') do
    begin
      Tok := Tok + Keys[J];
      Inc(J);
    end;
    Inc(J);
    Sent := True;
    if (Length(Tok) >= 2) and (Tok[1] = 'f') and (Tok[2] in ['0'..'9']) then
    begin
      Val(Copy(Tok, 2, 2), K, Code2);
      K := 269 + K;
    end
    else if Tok = 'down' then K := 259
    else if Tok = 'enter' then K := 13
    else if Tok = 'esc' then K := 27
    else if (Length(Tok) = 1) then K := Ord(Tok[1])
    else if (Copy(Tok, 1, 4) = 'alt+') and (Length(Tok) = 5) then K := -Ord(Tok[5])
    else begin K := 0; Sent := False; end;
    if Sent then
    begin
      if K < 0 then
        ProcSend(P, vy_proto.EvKey(PhysKey(-K, 4)))
      else
        ProcSend(P, vy_proto.EvKey(PhysKey(K, 0)));
    end;
    Pump(700);
  end;
  WriteLn(#$CD#$C5#$CE#$C0': ', S.Menu.MenuName[0], ' ', S.Menu.MenuName[1], ' ', S.Menu.MenuName[2], ' (',
    S.Menu.MenuCount[0], ' '#$D0#$D5#$CE#$CB#$D4#$A6#$D7' '#$D5' '#$D0#$C5#$D2#$DB#$CF#$CD#$D5'), '#$D0#$CF#$CD#$C9#$CC#$CF#$CB' '#$D0#$D2#$CF#$D4#$CF#$CB#$CF#$CC#$D5' ', S.Errors, ', '#$D6#$C9#$D7#$C1' ', P.Alive);
  for R := 0 to S.Grid.Rows - 1 do
  begin
    Line := '';
    for C := 0 to S.Grid.Cols - 1 do
    begin
      Cell := S.Grid.Cell[R * GridColsMax + C];
      if (Cell.Ch >= 32) and (Cell.Ch < 127) then Line := Line + Chr(Cell.Ch)
      else if Cell.Ch = 0 then Line := Line + ' '
      else Line := Line + UTF8Encode(WideChar(Cell.Ch));
    end;
    WriteLn(Line);
  end;
  ProcSend(P, EvClose);
  ProcStop(P);
end;

procedure Usage;
begin
  WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vyshnia-m0 [--scene desktop|rect|empty] [--pbm '#$E6#$E1#$EA#$EC'] [--ascii] [--invert] [--selftest|--selftest-quick] [--fb ['#$F0#$F2#$E9#$F3#$F4#$F2#$B6#$EA']] [--hold N] [--replay '#$E6#$E1#$EA#$EC'] [--desktop ['#$F0#$F2#$E9#$F3#$F4#$F2#$B6#$EA']] [--journal '#$E6#$E1#$EA#$EC'] [--app '#$F0#$F2#$EF#$E7#$F2#$E1#$ED#$E1'] [--scale N] [--showcase] [--hw-scheme ['#$EB#$EF#$F2#$B6#$EE#$F8']]');
end;

var
  I: LongInt;
  Arg, SceneName, PbmPath, Err: string;
  Ascii, Light, DoSelfTest, Quiet, UseFb, UseDesktop, UseShowcase: Boolean;
  FbDev, ReplayPath, JournalFile, AppPath: string;
  HoldSec, Code: LongInt;
  Wm: TWm;
  Lines: TStringList;
  PX, PY, K: LongInt;
  F: TFrame;
begin
  {$IFDEF WINDOWS}
  SetConsoleOutputCP(CP_UTF8);
  {$ENDIF}
  SceneName := 'desktop';
  PbmPath := '';
  Ascii := False;
  Light := False;
  DoSelfTest := False;
  UseFb := False;
  UseDesktop := False;
  UseShowcase := False;
  ReplayPath := '';
  JournalFile := '';
  AppPath := '';
  FbDev := '/dev/fb0';
  HoldSec := 0;
  I := 1;
  while I <= ParamCount do
  begin
    Arg := ParamStr(I);
    if Arg = '--scene' then
    begin
      Inc(I);
      if I > ParamCount then begin Usage; Halt(2); end;
      SceneName := ParamStr(I);
    end
    else if Arg = '--pbm' then
    begin
      Inc(I);
      if I > ParamCount then begin Usage; Halt(2); end;
      PbmPath := ParamStr(I);
    end
    else if Arg = '--fb' then
    begin
      UseFb := True;
      if (I < ParamCount) and (Copy(ParamStr(I + 1), 1, 2) <> '--') then
      begin
        Inc(I);
        FbDev := ParamStr(I);
      end;
    end
    else if Arg = '--desktop' then
    begin
      UseDesktop := True;
      if (I < ParamCount) and (Copy(ParamStr(I + 1), 1, 2) <> '--') then
      begin
        Inc(I);
        FbDev := ParamStr(I);
      end;
    end
    else if Arg = '--replay' then
    begin
      Inc(I);
      if I > ParamCount then begin Usage; Halt(2); end;
      ReplayPath := ParamStr(I);
    end
    else if Arg = '--journal' then
    begin
      Inc(I);
      if I > ParamCount then begin Usage; Halt(2); end;
      JournalFile := ParamStr(I);
    end
    else if Arg = '--app' then
    begin
      Inc(I);
      if I > ParamCount then begin Usage; Halt(2); end;
      AppPath := ParamStr(I);
    end
    else if Arg = '--scale' then
    begin
      Inc(I);
      if I > ParamCount then begin Usage; Halt(2); end;
      Val(ParamStr(I), SceneScale, Code);
      if (Code <> 0) or (SceneScale < 1) or (SceneScale > 8) then begin Usage; Halt(2); end;
    end
    else if Arg = '--appcheck' then
    begin
      Inc(I);
      if I + 1 > ParamCount then begin Usage; Halt(2); end;
      AppCheck(ParamStr(I), ParamStr(I + 1));
      Halt(0);
    end
    else if Arg = '--hold' then
    begin
      Inc(I);
      if I > ParamCount then begin Usage; Halt(2); end;
      Val(ParamStr(I), HoldSec, Code);
      if (Code <> 0) or (HoldSec < 0) then begin Usage; Halt(2); end;
    end
    else if Arg = '--showcase' then UseShowcase := True
    else if Arg = '--hw-scheme' then
    begin
      Arg := '';
      if I + 1 <= ParamCount then
        Arg := ParamStr(I + 1);
      if (Arg <> '') and (Arg[1] = '-') then
        Arg := '';
      if not HwBuildScheme(Arg, Err, SceneName) then
      begin
        WriteLn(StdErr, 'hw-scheme: ', SceneName);
        Halt(1);
      end;
      Write(Err);
      Halt(0);
    end
    else if Arg = '--ascii' then Ascii := True
    else if Arg = '--invert' then Light := True
    else if Arg = '--selftest' then DoSelfTest := True
    else if Arg = '--selftest-quick' then
    begin
      DoSelfTest := True;
      MonkeySteps := 400;
    end
    else begin Usage; Halt(2); end;
    Inc(I);
  end;

  { Host-адаптер ╕сну╓ лише у звичайному процес╕; самотести залишаються ╕зольованими. }
  if not DoSelfTest then
  begin
    InstallerHostBindHardware;
    InstallerHostBindPackages(GetEnvironmentVariable('WSM_BAZAR_SOURCE'));
    EditorHostBind;
    PackagesHostBind;
  end;

  if UseDesktop then
  begin
    Err := RunDesktop(FbDev, JournalFile, AppPath);
    WriteLn(Err);
    Halt(1);
  end;

  if DoSelfTest then
  begin
    SelfTest;
    WmSelfTest;
    M2SelfTest;
    M3SelfTest;
    TextSelfTest;
    ShowcaseSelfTest;
    MenuSelfTest;
    AppMenuSelfTest;
    ScaleSelfTest;
    DialogSelfTest;
    ResizeSelfTest;
    KeyWindowSelfTest;
    MonkeySelfTest;
    PressMenuSelfTest;
    RegionOracleSelfTest;
    CommanderSelfTest;
    AttentionSelfTest;
    SettingsSelfTest;
    MouseSelfTest;
    NetSelfTest;
    ClockSelfTest;
    DockTraySelfTest;
    DeskSelfTest;
    AboutSelfTest;
    GalaxySelfTest;
    OrnamentSelfTest;
    FrameTimeSelfTest;
    IconSelfTest;
    IconDragSelfTest;
    DashboardSelfTest;
    ServicesSelfTest;
    RealFsSelfTest;
    SysInfoSelfTest;
    HostHwSelfTest;
    HwReportSelfTest;
    HwModulesSelfTest;
    HwProfileSelfTest;
    InstallerAppSelfTest;
    InstallerEvidenceSelfTest;
    InstallerPlanSelfTest;
    ViewerSelfTest;
    TaskMgrSelfTest;
    CommanderUiSelfTest;
    LayerSelfTest;
    FilesLaunchSelfTest;
    CellsSelfTest;
    ProtoSelfTest;
    if Failures > 0 then
    begin
      WriteLn(Failures, ' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB' '#$CE#$C5' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
      Halt(1);
    end;
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
    Halt(0);
  end;

  if ReplayPath <> '' then
  begin
    if not FileExists(ReplayPath) then
    begin
      WriteLn(#$CE#$C5#$CD#$C1#$A4' '#$C6#$C1#$CA#$CC#$C1': ', ReplayPath);
      Halt(1);
    end;
    if UseShowcase then
      BuildShowcase(Wm, F)
    else
      BuildDesktop(Wm, F);
    PX := 0; PY := 0;
    Lines := TStringList.Create;
    try
      Lines.LoadFromFile(ReplayPath);
      for K := 0 to Lines.Count - 1 do
      begin
        Err := ReplayLine(Wm, F, PX, PY, Lines[K]);
        if Err <> '' then
        begin
          WriteLn(Err);
          Halt(1);
        end;
        if Wm.QuitRequested then
          Break;   { команда "вийти" зупиня╓ сеанс: решта журналу не викону╓ться }
      end;
    finally
      Lines.Free;
    end;
  end
  else if not BuildScene(SceneName, F) then
  begin
    WriteLn(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$D3#$C3#$C5#$CE#$C1': ', SceneName);
    Halt(2);
  end;
  Quiet := (PbmPath <> '') or UseFb;
  if PbmPath <> '' then
  begin
    Err := WritePbm(F, PbmPath);
    if Err <> '' then
    begin
      WriteLn(Err);
      Halt(1);
    end;
  end;
  if UseFb then
  begin
    Err := ShowOnFramebuffer(F, FbDev, HoldSec);
    if Err <> '' then
    begin
      WriteLn(Err);
      Halt(1);
    end;
  end;
  if not Quiet then
    PrintFrame(F, Ascii, Light);
end.
