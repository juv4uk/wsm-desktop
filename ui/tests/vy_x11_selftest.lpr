{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_x11_selftest;

{ Перевірка вікна X11. Без дисплея лише пропуск; з дисплеєм кадр показується й
  читається назад із сервера, а події з каналу проходять через vy_input. }

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  BaseUnix, vy_frame, vy_fb, vy_input, vy_events, vy_x11;

var
  Failed: LongInt = 0;

procedure Check(Ok: Boolean; const Name: string);
begin
  if Ok then WriteLn('ok   ', Name)
  else
  begin
    WriteLn('FAIL ', Name);
    Inc(Failed);
  end;
end;

{ Подія сервера X11: 32 байти (код, деталь, час, координати у вікні). }
procedure ServerEvent(Fd, Code, Detail, Time, PX, PY: LongInt);
var
  E: array[0..31] of Byte;
begin
  FillChar(E, SizeOf(E), 0);
  E[0] := Code;
  E[1] := Detail;
  E[4] := Time and $FF;
  E[24] := PX and $FF;
  E[25] := PX shr 8;
  E[26] := PY and $FF;
  E[27] := PY shr 8;
  fpWrite(Fd, E, SizeOf(E));
end;

{ Сервер замінено каналом: дисплей не потрібен. }
procedure EventsCheck;
var
  X: TX11;
  Inp: TInput;
  Server, Keys: TFilDes;
  Ev: array[0..15] of TInEvent;
  Close: array[0..31] of Byte;
  N, I, Downs, Right: LongInt;
begin
  FillChar(X, SizeOf(X), 0);
  fpPipe(Server);
  fpPipe(Keys);
  fpFcntl(Keys[0], F_SETFL, O_NONBLOCK);
  X.Fd := Server[0];
  X.PipeW := Keys[1];
  X.WmProtocols := 100;
  X.WmDelete := 101;
  SetLength(X.Pending, 4096);
  OpenInputFrom(Inp, Keys[0], 640, 480);

  ServerEvent(Server[1], 6, 0, 1, 30, 40);      { рух }
  ServerEvent(Server[1], 4, 3, 2, 30, 40);      { права кнопка }
  ServerEvent(Server[1], 2, 38, 3, 30, 40);     { клавіша A: 30 + 8 }
  ServerEvent(Server[1], 3, 38, 9, 30, 40);     { автоповтор сервера: пара з тим самим часом }
  ServerEvent(Server[1], 2, 38, 9, 30, 40);
  ServerEvent(Server[1], 3, 38, 12, 30, 40);    { справжнє відпускання }
  X11Pump(X);
  N := PollInput(Inp, Ev);
  Downs := 0;
  Right := 0;
  for I := 0 to N - 1 do
  begin
    if Ev[I].Kind = 3 then Inc(Downs);
    if Ev[I].Kind = 5 then Inc(Right);
  end;
  Check((N >= 1) and (Ev[0].Kind = 0) and (Ev[0].X = 30) and (Ev[0].Y = 40), 'рух миші');
  Check(Right = 1, 'права кнопка');
  Check(Downs = 1, 'автоповтор сервера відкинуто');
  Check((Inp.HeldKey = 0) and not X.CloseRequested, 'клавішу відпущено');

  FillChar(Close, SizeOf(Close), 0);
  Close[0] := 33 or $80;
  Close[8] := 100;
  Close[12] := 101;
  fpWrite(Server[1], Close, SizeOf(Close));
  X11Pump(X);
  Check(X.CloseRequested, 'хрестик вікна закриває стіл');
  CloseInput(Inp);
  X11Close(X);
  fpClose(Server[1]);
end;

var
  X: TX11;
  Inp: TInput;
  F: TFrame;
  Ev: array[0..15] of TInEvent;
  Row: array of Byte;
  Err, Display: string;
  I, N: LongInt;
  Clicked, Typed: Boolean;

begin
  Check(X11IsDisplay(':0') and X11IsDisplay(':12.0'), 'дисплей впізнано');
  Check(not X11IsDisplay('/dev/fb0') and not X11IsDisplay(''), 'пристрій не дисплей');
  EventsCheck;
  Display := fpGetEnv('DISPLAY');
  if not X11IsDisplay(Display) then
    WriteLn('пропуск: немає дисплея X11')
  else
  begin
    Err := X11Open(Display, 320, 200, X, Inp);
    Check(Err = '', 'вікно відкрито ' + Err);
    if Err = '' then
    begin
      FrameInit(F, 320, 200);
      for I := 0 to 319 do FrameSetPhys(F, I, 100, I < 160);
      { Чекаємо, доки сервер покаже вікно: до того читати з нього нема чого. }
      for I := 1 to 50 do
      begin
        X11Pump(X);
        fpSelect(0, nil, nil, nil, 20);
      end;
      Check(X11Show(X, F) = '', 'кадр надіслано');
      SetLength(Row, 320 * 4);
      Err := X11ReadRow(X, 100, Row);
      Check(Err = '', 'рядок прочитано ' + Err);
      Check((Err = '') and (Row[2] = InkR) and (Row[1] = InkG) and (Row[0] = InkB),
        'чорнило там, де чорні пікселі');
      Check((Err = '') and (Row[200 * 4 + 2] = PaperR) and (Row[200 * 4] = PaperB),
        'папір там, де білі');

      { Справжня миша над вікном теж пише в канал: спершу вичитуємо. }
      repeat until PollInput(Inp, Ev) = 0;
      InputWrite(X.PipeW, 3, 0, 10);
      InputWrite(X.PipeW, 3, 1, 20);
      InputWrite(X.PipeW, 1, $110, 1);
      InputWrite(X.PipeW, 0, 0, 0);
      InputWrite(X.PipeW, 1, 30, 1);    { KEY_A }
      InputWrite(X.PipeW, 1, 30, 0);
      InputWrite(X.PipeW, 0, 0, 0);
      N := PollInput(Inp, Ev);
      Clicked := False;
      Typed := False;
      for I := 0 to N - 1 do
      begin
        if (Ev[I].Kind = 1) and (Ev[I].X = 10) and (Ev[I].Y = 20) then Clicked := True;
        if (Ev[I].Kind = 3) and (Ev[I].Key = Ord('a')) then Typed := True;
      end;
      Check(Clicked, 'натискання миші дійшло з координатами');
      Check(Typed, 'клавіша дійшла');
      CloseInput(Inp);
      X11Close(X);
    end;
  end;
  if Failed > 0 then Halt(1);
  WriteLn('vy_x11: усе пройдено');
end.
