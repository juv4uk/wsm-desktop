{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  vyshnia-m0: демонстрація і перевірка ядра UI (віха M0, #948).

    vyshnia-m0                         сцена desktop у терміналі
    vyshnia-m0 --scene rect|empty      інша сцена
    vyshnia-m0 --pbm FILE              записати кадр у PBM (існуючий файл не чіпає)
    vyshnia-m0 --ascii                 без Unicode-блоків (для старих терміналів)
    vyshnia-m0 --invert                для світлого фону термінала
    vyshnia-m0 --selftest              перевірки відсікання й формату
    vyshnia-m0 --fb [ПРИСТРІЙ]         показати у фреймбуфері Linux (типово /dev/fb0)
    vyshnia-m0 --hold N                тримати кадр N секунд (типово без кінця)

  Коди виходу: 0 успіх, 1 помилка перевірки чи запису, 2 помилка використання.
}
program vyshnia_m0;

{$mode objfpc}{$H+}

uses
  {$IFDEF WINDOWS}Windows,{$ENDIF}
  SysUtils, vy_frame, vy_out, vy_scene, vy_fb;

var
  Failures: LongInt = 0;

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
  Check('stride 10 пікселів = 2 байти', F.Stride = 2);
  Check('новий кадр білий', CountBlack(F) = 0);
  FrameSet(F, 0, 0, True);
  Check('піксель (0,0) = старший біт першого байта', F.Bits[0] = $80);
  FrameSet(F, 9, 0, True);
  Check('піксель (9,0) = біт 6 другого байта', F.Bits[1] = $40);
  FrameSet(F, -1, 0, True);
  FrameSet(F, 10, 0, True);
  FrameSet(F, 0, -1, True);
  FrameSet(F, 0, 4, True);
  Check('піксель поза кадром ігнорується', CountBlack(F) = 2);
  Check('читання поза кадром = білий', not FrameGet(F, 99, 99));
  FillRect(F, -5, -5, 100, 100, PatBlack);
  Check('заливка більша за кадр відсікається', CountBlack(F) = 40);
  Padding := True;
  for Y := 0 to 3 do
    if (F.Bits[Y * 2 + 1] and $3F) <> 0 then
      Padding := False;
  Check('біти-заповнювачі рядка лишаються нулями', Padding);
  FillRect(F, 5, 5, 5, 5, PatBlack);
  FillRect(F, 3, 3, 2, 2, PatBlack);
  Check('порожній і від''ємний прямокутник нічого не міняють', CountBlack(F) = 40);
  FrameInit(F, 0, 0);
  FillRect(F, 0, 0, 10, 10, PatBlack);
  Check('кадр 0x0 не падає', Length(F.Bits) = 0);
  FrameInit(F, 16, 16);
  FillRect(F, 0, 0, 16, 16, PatGray50);
  Check('сіре 50% = рівно половина пікселів', CountBlack(F) = 128);
  FrameInit(F, 16, 16);
  FillRect(F, 3, 0, 11, 8, PatGray50);
  Check('візерунок прив''язаний до глобальних координат', FrameGet(F, 3, 0) = FrameGet(F, 11, 8));
  { фреймбуфер: 32 біти XRGB }
  Info.Width := 240; Info.Height := 170; Info.Bpp := 32; Info.Stride := 240 * 4;
  Info.RedOff := 16; Info.RedLen := 8; Info.GreenOff := 8; Info.GreenLen := 8;
  Info.BlueOff := 0; Info.BlueLen := 8;
  Check('упаковка білого в XRGB8888', PackRgb(Info, 255, 255, 255) = $00FFFFFF);
  Check('упаковка R у XRGB8888', PackRgb(Info, 255, 0, 0) = $00FF0000);
  Info.Bpp := 16; Info.RedOff := 11; Info.RedLen := 5; Info.GreenOff := 5; Info.GreenLen := 6;
  Info.BlueOff := 0; Info.BlueLen := 5;
  Check('упаковка білого в RGB565', PackRgb(Info, 255, 255, 255) = $FFFF);
  FrameInit(F, 120, 80);
  Info.Width := 359; Info.Height := 250;
  Check('екран менший за 3x масштаб лишає 2x', FbScale(Info, F, Sc, Ox, Oy) and (Sc = 2));
  Info.Width := 100;
  Check('екран менший за кадр відхиляється', not FbScale(Info, F, Sc, Ox, Oy));
  Info.Width := 480; Info.Height := 320; Info.Bpp := 32; Info.Stride := 480 * 4;
  Info.RedOff := 16; Info.RedLen := 8; Info.GreenOff := 8; Info.GreenLen := 8;
  Info.BlueOff := 0; Info.BlueLen := 8;
  FbScale(Info, F, Sc, Ox, Oy);
  Check('масштаб 4x центрується без зсуву', (Sc = 4) and (Ox = 0) and (Oy = 0));
  FrameSet(F, 0, 0, True);
  SetLength(Buf, Info.Stride * Info.Height);
  Check('малювання в пам''ять', RenderToBuffer(Info, F, @Buf[0]));
  Check('чорний піксель кадру = колір інку в усіх 4x4', (Buf[0] = InkB) and (Buf[3 * Info.Stride + 12] = InkB));
  Check('наступний піксель = колір паперу', Buf[16] = PaperB);
end;

procedure Usage;
begin
  WriteLn('Використання: vyshnia-m0 [--scene desktop|rect|empty] [--pbm ФАЙЛ] [--ascii] [--invert] [--selftest] [--fb [ПРИСТРІЙ]] [--hold N]');
end;

var
  I: LongInt;
  Arg, SceneName, PbmPath, Err: string;
  Ascii, Light, DoSelfTest, Quiet, UseFb: Boolean;
  FbDev: string;
  HoldSec, Code: LongInt;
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
    else if Arg = '--hold' then
    begin
      Inc(I);
      if I > ParamCount then begin Usage; Halt(2); end;
      Val(ParamStr(I), HoldSec, Code);
      if (Code <> 0) or (HoldSec < 0) then begin Usage; Halt(2); end;
    end
    else if Arg = '--ascii' then Ascii := True
    else if Arg = '--invert' then Light := True
    else if Arg = '--selftest' then DoSelfTest := True
    else begin Usage; Halt(2); end;
    Inc(I);
  end;

  if DoSelfTest then
  begin
    SelfTest;
    if Failures > 0 then
    begin
      WriteLn(Failures, ' перевірок не пройдено');
      Halt(1);
    end;
    WriteLn('усі перевірки пройдено');
    Halt(0);
  end;

  if not BuildScene(SceneName, F) then
  begin
    WriteLn('невідома сцена: ', SceneName);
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
