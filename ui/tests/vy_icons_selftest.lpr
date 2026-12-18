{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_icons: каталог, меж╕ ╕ндекс╕в ╕ двостильовий контракт.
  Перев╕ря╓ кожну ╕конку 32x32 через публ╕чний API малювання.
  Без диска й мереж╕. }

program vy_icons_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_region, vy_frame, vy_icons;

const
  ExpectedNames: array[0..6] of string = (
    #$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2'',
    #$EE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1'',
    #$E4#$C9#$D3#$D0#$C5#$D4#$DE#$C5#$D2'',
    #$FA#$C5#$D2#$CE#$CF'',
    #$FD#$C9#$D4#$CF#$CB'',
    #$B6#$CE#$D3#$D4#$C1#$CC#$D1#$D4#$CF#$D2'',
    #$F7#$C9#$DB#$CE#$D1''
  );

  { Об'╓мний дизеринг допуска╓ться лише для шестерн╕, зерна та яг╕д.
    Решта чотири п╕ктограми мають бути поб╕тово однаковими в обох стилях. }
  ExpectedDither: array[0..6] of Boolean = (
    False, True, False, True, False, False, True
  );

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Cond: Boolean; const What: string);
begin
  Inc(Checks);
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

function FrameBlackCount(const F: TFrame): LongInt;
var
  X, Y: LongInt;
begin
  Result := 0;
  for Y := 0 to IconSize - 1 do
    for X := 0 to IconSize - 1 do
      if FrameGet(F, X, Y) then
        Inc(Result);
end;

procedure TestCatalog;
var
  I: LongInt;
begin
  Check(IconCount = Length(ExpectedNames), #$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$A6#$CB#$CF#$CE#$CF#$CB' '#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$C1#$A4' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7#$D5'');

  for I := 0 to IconCount - 1 do
  begin
    Check(IconName(I) = ExpectedNames[I],
      #$CE#$C1#$DA#$D7#$C1' '#$A6#$CB#$CF#$CE#$CB#$C9' ' + IntToStr(I) + ' '#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$C1#$A4' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7#$D5'');
    Check(IconInkCount(I) > 0,
      #$A6#$CB#$CF#$CE#$CB#$C1' ' + ExpectedNames[I] + ' '#$CD#$C1#$A4' '#$DE#$CF#$D2#$CE#$A6' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6'');
  end;

  Check(IconName(-1) = '', #$A6#$CE#$C4#$C5#$CB#$D3' -1 -> '#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$CE#$C1#$DA#$D7#$C1'');
  Check(IconName(IconCount) = '', #$A6#$CE#$C4#$C5#$CB#$D3' '#$DA#$C1' '#$CD#$C5#$D6#$C5#$C0' -> '#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$CE#$C1#$DA#$D7#$C1'');
end;

procedure TestStyleSelection;
begin
  Check(IconStyleApply(0), #$D3#$D4#$C9#$CC#$D8' 0 '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'');
  Check(not IconStyleApply(-1), #$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CA' '#$D3#$D4#$C9#$CC#$D8' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'');
  Check(not IconStyleApply(IconStyleCount), #$D3#$D4#$C9#$CC#$D8' '#$DA#$C1' '#$CD#$C5#$D6#$C5#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'');

  { Невдалий виб╕р не повинен зм╕нити чинний стиль. }
  Check(IconStyleApply(0), #$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C9' '#$D3#$D4#$C9#$CC#$D8' 0 '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CD'');
  Check(IconStyleApply(1), #$D3#$D4#$C9#$CC#$D8' 1 '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'');
  Check(not IconStyleApply(99), #$C4#$CF#$D7#$A6#$CC#$D8#$CE#$C9#$CA' '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$D3#$D4#$C9#$CC#$D8' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'');
  Check(IconStyleApply(0), #$D0#$A6#$D3#$CC#$D1' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB' '#$D3#$D4#$C9#$CC#$D8' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4#$D4#$D8#$D3#$D1' '#$C4#$CF' 0');
end;

procedure TestDitherContract;
var
  Plain, Mixed: TFrame;
  I, X, Y, PlainCount, MixedCount, Different: LongInt;
  Expected: Boolean;
begin
  for I := 0 to IconCount - 1 do
  begin
    Expected := ExpectedDither[I];

    FrameInit(Plain, IconSize, IconSize);
    Check(IconStyleApply(0), #$D7#$C9#$C2#$A6#$D2' '#$D0#$CC#$C1#$D3#$CB#$CF#$C7#$CF' '#$D3#$D4#$C9#$CC#$C0' '#$C4#$CC#$D1' ' + ExpectedNames[I]);
    DrawIcon(Plain, 0, 0, I, False);
    PlainCount := FrameBlackCount(Plain);
    Check(PlainCount > 0, #$D0#$CC#$C1#$D3#$CB#$C9#$CA' '#$D2#$C5#$CE#$C4#$C5#$D2' '#$CE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA': ' + ExpectedNames[I]);
    Check(PlainCount = IconInkCount(I),
      'IconInkCount '#$D5#$DA#$C7#$CF#$C4#$D6#$C5#$CE#$C9#$CA' '#$A6#$DA' '#$D0#$CC#$C1#$D3#$CB#$C9#$CD' '#$CB#$C1#$C4#$D2#$CF#$CD': ' + ExpectedNames[I]);

    FrameInit(Mixed, IconSize, IconSize);
    Check(IconStyleApply(1), #$D7#$C9#$C2#$A6#$D2' '#$DA#$CD#$A6#$DB#$C1#$CE#$CF#$C7#$CF' '#$D3#$D4#$C9#$CC#$C0' '#$C4#$CC#$D1' ' + ExpectedNames[I]);
    DrawIcon(Mixed, 0, 0, I, False);
    MixedCount := FrameBlackCount(Mixed);
    Check(MixedCount > 0, #$DA#$CD#$A6#$DB#$C1#$CE#$C9#$CA' '#$D2#$C5#$CE#$C4#$C5#$D2' '#$CE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA': ' + ExpectedNames[I]);
    Check(MixedCount = IconInkCount(I),
      'IconInkCount '#$D5#$DA#$C7#$CF#$C4#$D6#$C5#$CE#$C9#$CA' '#$DA#$A6' '#$DA#$CD#$A6#$DB#$C1#$CE#$C9#$CD' '#$CB#$C1#$C4#$D2#$CF#$CD': ' + ExpectedNames[I]);

    Different := 0;
    for Y := 0 to IconSize - 1 do
      for X := 0 to IconSize - 1 do
        if FrameGet(Plain, X, Y) <> FrameGet(Mixed, X, Y) then
          Inc(Different);

    if Expected then
      Check(Different > 0,
        #$C4#$C9#$DA#$C5#$D2#$C9#$CE#$C7' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$CC#$C9#$DB#$C5' '#$CF#$C2''''#$A4#$CD#$CE#$D5' '#$C6#$CF#$D2#$CD#$D5': ' + ExpectedNames[I])
    else
      Check(Different = 0,
        #$D0#$CC#$C1#$D3#$CB#$C1' '#$D0#$A6#$CB#$D4#$CF#$C7#$D2#$C1#$CD#$C1' '#$CE#$C5#$DA#$CD#$A6#$CE#$CE#$C1' '#$CD#$A6#$D6' '#$D3#$D4#$C9#$CC#$D1#$CD#$C9': ' + ExpectedNames[I]);
  end;

  Check(IconStyleApply(0), #$D0#$A6#$D3#$CC#$D1' '#$D0#$CF#$D2#$A6#$D7#$CE#$D1#$CE#$CE#$D1' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$D0#$CC#$C1#$D3#$CB#$C9#$CA' '#$D3#$D4#$C9#$CC#$D8'');
end;

procedure TestInvalidDrawIsNoop;
var
  F: TFrame;
  X, Y: LongInt;
  Unchanged: Boolean;
begin
  FrameInit(F, IconSize, IconSize);

  { Початковий кадр повн╕стю чорний, тому будь-який запис стане пом╕тним. }
  for Y := 0 to IconSize - 1 do
    for X := 0 to IconSize - 1 do
      FrameSet(F, X, Y, True);

  DrawIcon(F, 0, 0, -1, False);
  DrawIcon(F, 0, 0, IconCount, False);

  Unchanged := True;
  for Y := 0 to IconSize - 1 do
    for X := 0 to IconSize - 1 do
      if not FrameGet(F, X, Y) then
        Unchanged := False;

  Check(Unchanged, #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$A6' '#$A6#$CE#$C4#$C5#$CB#$D3#$C9' DrawIcon '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$C0#$D4#$D8' '#$CB#$C1#$C4#$D2'');
end;

procedure FillChecker(var F: TFrame);
var
  X, Y: LongInt;
begin
  FrameInit(F, IconSize, IconSize);
  for Y := 0 to IconSize - 1 do
    for X := 0 to IconSize - 1 do
      FrameSet(F, X, Y, ((X + Y) and 1) = 0);
end;

procedure TestInverseAndTransparency;
var
  Base, Normal, Inverse: TFrame;
  I, Style, X, Y, SameCount, DifferentCount: LongInt;
  A, B, Original: Boolean;
begin
  for Style := 0 to IconStyleCount - 1 do
    for I := 0 to IconCount - 1 do
    begin
      FillChecker(Base);
      FrameClone(Base, Normal);
      FrameClone(Base, Inverse);

      Check(IconStyleApply(Style), #$D3#$D4#$C9#$CC#$D8' '#$C4#$CC#$D1' '#$A6#$CE#$D7#$C5#$D2#$D3#$A6#$A7' ' + ExpectedNames[I]);
      DrawIcon(Normal, 0, 0, I, False);
      DrawIcon(Inverse, 0, 0, I, True);

      SameCount := 0;
      DifferentCount := 0;
      for Y := 0 to IconSize - 1 do
        for X := 0 to IconSize - 1 do
        begin
          Original := FrameGet(Base, X, Y);
          A := FrameGet(Normal, X, Y);
          B := FrameGet(Inverse, X, Y);

          if A = B then
          begin
            Inc(SameCount);
            Check(A = Original,
              #$D0#$D2#$CF#$DA#$CF#$D2#$C9#$CA' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8' '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4' '#$C6#$CF#$CE': ' + ExpectedNames[I]);
          end
          else
          begin
            Inc(DifferentCount);
            Check(A <> B,
              #$CE#$C1#$CD#$C1#$CC#$D8#$CF#$D7#$C1#$CE#$C9#$CA' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8' '#$D4#$CF#$DE#$CE#$CF' '#$A6#$CE#$D7#$C5#$D2#$D4#$D5#$A4#$D4#$D8#$D3#$D1': ' + ExpectedNames[I]);
          end;
        end;

      Check(SameCount > 0,
        #$A6#$CB#$CF#$CE#$CB#$C1' '#$CD#$C1#$A4' '#$D0#$D2#$CF#$DA#$CF#$D2#$A6' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6': ' + ExpectedNames[I]);
      Check(DifferentCount > 0,
        #$A6#$CB#$CF#$CE#$CB#$C1' '#$CD#$C1#$A4' '#$D7#$C9#$C4#$C9#$CD#$A6' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6': ' + ExpectedNames[I]);
    end;

  Check(IconStyleApply(0), #$A6#$CE#$D7#$C5#$D2#$D3#$A6#$CA#$CE#$C9#$CA' '#$D4#$C5#$D3#$D4' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$D0#$CC#$C1#$D3#$CB#$C9#$CA' '#$D3#$D4#$C9#$CC#$D8'');
end;

procedure TestClipping;
var
  Base, Full, Clipped: TFrame;
  I, X, Y, InsideCount, OutsideCount: LongInt;
  Expected, Actual, Original: Boolean;
begin
  for I := 0 to IconCount - 1 do
  begin
    FillChecker(Base);
    FrameClone(Base, Full);
    FrameClone(Base, Clipped);

    RgnClear(Clipped.Clip);
    RgnAddRect(Clipped.Clip, MakeRect(8, 8, 24, 24));
    Clipped.ClipOn := True;

    Check(IconStyleApply(0), #$D3#$D4#$C9#$CC#$D8' '#$C4#$CC#$D1' clipping ' + ExpectedNames[I]);
    DrawIcon(Full, 0, 0, I, False);
    DrawIcon(Clipped, 0, 0, I, False);

    InsideCount := 0;
    OutsideCount := 0;
    for Y := 0 to IconSize - 1 do
      for X := 0 to IconSize - 1 do
      begin
        Expected := FrameGet(Full, X, Y);
        Actual := FrameGet(Clipped, X, Y);
        Original := FrameGet(Base, X, Y);

        if RgnContains(Clipped.Clip, X, Y) then
        begin
          Inc(InsideCount);
          Check(Actual = Expected,
            #$D7#$D3#$C5#$D2#$C5#$C4#$C9#$CE#$A6' clip '#$D7#$A6#$C4#$D4#$D7#$CF#$D2#$C0#$A4#$D4#$D8#$D3#$D1' '#$D0#$CF#$D7#$CE#$C9#$CA' '#$D2#$C5#$CE#$C4#$C5#$D2': ' + ExpectedNames[I]);
        end
        else
        begin
          Inc(OutsideCount);
          Check(Actual = Original,
            #$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' clip '#$C6#$CF#$CE' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4#$D4#$D8#$D3#$D1': ' + ExpectedNames[I]);
        end;
      end;

    Check(InsideCount = 16 * 16,
      'clip '#$CD#$C1#$A4' '#$CF#$DE#$A6#$CB#$D5#$D7#$C1#$CE#$D5' '#$D0#$CC#$CF#$DD#$D5' 256 '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7': ' + ExpectedNames[I]);
    Check(OutsideCount = IconSize * IconSize - 16 * 16,
      #$DA#$CF#$D7#$CE#$A6#$DB#$CE#$D1' '#$CF#$C2#$CC#$C1#$D3#$D4#$D8' clip '#$CE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$D1': ' + ExpectedNames[I]);
  end;
end;

begin
  TestCatalog;
  TestStyleSelection;
  TestDitherContract;
  TestInvalidDrawIsNoop;
  TestInverseAndTransparency;
  TestClipping;

  WriteLn('vy_icons selftest: ', Checks, ' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB', ', Failures, ' '#$DA#$C2#$CF#$A7#$D7'');
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
  Halt(Failures);
end.
