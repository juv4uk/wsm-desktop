{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Самотест bazar_cpu_isa: сп╕льний р╕вень x86-64 з /proc/cpuinfo.

  Зам╕ню╓ видалений Python-тест tests/test_cpu_isa.py: т╕ сам╕ правила
  (р╕вн╕ накопичувальн╕, в╕дсутн╕й baseline це нев╕домо, а не v1, перетин
  по вс╕х блоках CPU, неповн╕ дан╕ в╕дхиляються), але на FPC.
}
program bazar_cpu_isa_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, Classes, bazar_cpu_isa;

const
  V1 = 'sse2 lm';
  V2 = V1 + ' cx16 lahf_lm popcnt pni ssse3 sse4_1 sse4_2';
  V3 = V2 + ' avx avx2 bmi1 bmi2 f16c fma abm movbe xsave';
  V4 = V3 + ' avx512f avx512bw avx512cd avx512dq avx512vl';
  { Skylake i5-6400 (проф╕ль власника): AVX2, FMA, BMI2, без AVX-512. }
  SKYLAKE = V3 + ' adx aes pclmulqdq rdrand rdseed vmx smep smap pcid';

var
  Failures, Total: LongInt;

procedure Check(Cond: Boolean; const What: string);
begin
  Inc(Total);
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

{ Один блок /proc/cpuinfo. }
function Block(Num: LongInt; const Flags: string): string;
begin
  Result := 'processor'#9': ' + IntToStr(Num) + #10 +
    'vendor_id'#9': GenuineIntel'#10 +
    'flags'#9#9': ' + Flags + #10#10;
end;

function LevelOf(const Text: string; out Err: string): LongInt;
var
  L: Byte;
begin
  if DetectCpuIsaLevelFromText(Text, L, Err) then
    Result := L
  else
    Result := -1;
end;

procedure ExpectLevel(const Name, Text: string; Want: LongInt);
var
  Err: string;
  Got: LongInt;
begin
  Got := LevelOf(Text, Err);
  Check(Got = Want, Name + ': р╕вень ' + IntToStr(Got) + ', оч╕кувався ' +
    IntToStr(Want) + ' ' + Err);
end;

procedure ExpectRefusal(const Name, Text, Code: string);
var
  Err: string;
  L: Byte;
  Ok: Boolean;
begin
  L := 99;
  Ok := DetectCpuIsaLevelFromText(Text, L, Err);
  Check(not Ok, Name + ': ма╓ бути в╕дмова');
  Check(L = 0, Name + ': р╕вень при в╕дмов╕ ма╓ бути 0, а не ' + IntToStr(L));
  Check(Pos(Code + ':', Err) = 1, Name + ': код ' + Code + ', отримано: ' + Err);
end;

procedure TestLevels;
begin
  ExpectLevel('v1', Block(0, V1), 1);
  ExpectLevel('v2', Block(0, V2), 2);
  ExpectLevel('v3', Block(0, V3), 3);
  ExpectLevel('v4', Block(0, V4), 4);
  { Браку╓ одного ознаки р╕вня: р╕вень нижчий, а не "майже v2". }
  ExpectLevel('v2 без popcnt це v1',
    Block(0, 'sse2 lm cx16 lahf_lm pni ssse3 sse4_1 sse4_2'), 1);
  ExpectLevel('v2 без sse4_2 це v1',
    Block(0, 'sse2 lm cx16 lahf_lm popcnt pni ssse3 sse4_1'), 1);
  ExpectLevel('avx без avx2 це v2, а не майже v3',
    Block(0, V2 + ' avx f16c fma'), 2);
  ExpectLevel('v3 без movbe це v2',
    Block(0, V2 + ' avx avx2 bmi1 bmi2 f16c fma abm xsave'), 2);
  ExpectLevel('v3 без xsave це v2',
    Block(0, V2 + ' avx avx2 bmi1 bmi2 f16c fma abm movbe'), 2);
  ExpectLevel('v4 без avx512vl це v3',
    Block(0, V3 + ' avx512f avx512bw avx512cd avx512dq'), 3);
  { Р╕вн╕ накопичувальн╕: сам╕ AVX-512 без v2/v3 не роблять машину v4. }
  ExpectLevel('сам╕ avx512 це v1',
    Block(0, V1 + ' avx512f avx512bw avx512cd avx512dq avx512vl'), 1);
  ExpectLevel('Skylake i5-6400 це v3', Block(0, SKYLAKE), 3);
end;

{ Кожна ознака р╕вня обов'язкова: без будь-яко╖ одно╖ р╕вень пада╓ на один. }
procedure TestEachFeature;
var
  Base, Added, Rest: TStringList;
  Level, I, J: LongInt;
  Flags, Err: string;
  Sets: array[1..4] of string;
begin
  Sets[1] := V1;
  Sets[2] := V2;
  Sets[3] := V3;
  Sets[4] := V4;
  Base := TStringList.Create;
  Added := TStringList.Create;
  Rest := TStringList.Create;
  try
    for Level := 2 to 4 do
    begin
      Base.Delimiter := ' ';
      Base.StrictDelimiter := True;
      Base.DelimitedText := Sets[Level - 1];
      Added.Delimiter := ' ';
      Added.StrictDelimiter := True;
      Added.DelimitedText := Sets[Level];
      { Лиша╓мо лише ознаки, яких нема в нижчому р╕вн╕. }
      for I := Added.Count - 1 downto 0 do
        if Base.IndexOf(Added[I]) >= 0 then
          Added.Delete(I);
      Check(Added.Count >= 5, 'р╕вень ' + IntToStr(Level) + ' дода╓ ознаки');
      for I := 0 to Added.Count - 1 do
      begin
        Rest.Clear;
        Rest.Delimiter := ' ';
        Rest.StrictDelimiter := True;
        Rest.DelimitedText := Sets[Level];
        J := Rest.IndexOf(Added[I]);
        Rest.Delete(J);
        Flags := Rest.DelimitedText;
        Check(LevelOf(Block(0, Flags), Err) = Level - 1,
          'без ' + Added[I] + ' р╕вень ' + IntToStr(Level) + ' пада╓ до ' +
          IntToStr(Level - 1) + ' (' + Err + ')');
      end;
    end;
  finally
    Rest.Free;
    Added.Free;
    Base.Free;
  end;
end;

procedure TestTokens;
begin
  ExpectLevel('рег╕стр ознак не важливий', Block(0, 'SSE2 LM'), 1);
  ExpectLevel('повтори й табуляц╕╖', Block(0, 'sse2'#9'sse2   lm'#9), 1);
  { Ключ "vmx flags" це не "flags": його ознаки не рахуються. }
  ExpectLevel('vmx flags не п╕дм╕ня╓ flags',
    'processor'#9': 0'#10'flags'#9': ' + V2 + #10 +
    'vmx flags'#9': ' + V3 + #10#10, 2);
  { Перше "flags" у блоц╕ вигра╓. }
  ExpectLevel('друге flags у блоц╕ ╕гнору╓ться',
    'processor'#9': 0'#10'flags'#9': ' + V2 + #10 +
    'flags'#9': ' + V4 + #10#10, 2);
  { П╕дрядок не зб╕га╓ться з ознакою: sse2x не ╓ sse2. }
  ExpectRefusal('ознака з довшою назвою це не ознака',
    Block(0, 'sse2x lmx'), 'cpuinfo.baseline-incomplete');
end;

procedure TestBaseline;
begin
  ExpectRefusal('без sse2 ╕ lm', Block(0, 'sse fpu'),
    'cpuinfo.baseline-incomplete');
  ExpectRefusal('sse2 без lm (не x86-64)', Block(0, 'sse2'),
    'cpuinfo.baseline-incomplete');
  ExpectRefusal('lm без sse2', Block(0, 'lm'),
    'cpuinfo.baseline-incomplete');
end;

procedure TestBlocks;
begin
  { Перетин по вс╕х процесорах: г╕бридна/неоднор╕дна система. }
  ExpectLevel('перетин: v3 ╕ v2 дають v2',
    Block(0, V3) + Block(1, V2), 2);
  ExpectLevel('перетин: v4, v3, v1 дають v1',
    Block(0, V4) + Block(1, V3) + Block(2, V1), 1);
  ExpectLevel('однаков╕ блоки збер╕гають р╕вень',
    Block(0, V3) + Block(1, V3) + Block(2, V3) + Block(3, V3), 3);
  { Один блок без processor допустимий: стар╕ ядра, вир╕заний вив╕д. }
  ExpectLevel('один блок без processor',
    'flags'#9': ' + V2 + #10, 2);
  ExpectRefusal('порожн╕й текст', '', 'cpuinfo.empty');
  ExpectRefusal('лише порожн╕ рядки', #10#10'   '#10, 'cpuinfo.empty');
  ExpectRefusal('блок без flags',
    'processor'#9': 0'#10'vendor_id'#9': GenuineIntel'#10#10,
    'cpuinfo.flags-incomplete');
  ExpectRefusal('порожн╕й flags',
    'processor'#9': 0'#10'flags'#9': '#10#10, 'cpuinfo.flags-incomplete');
  ExpectRefusal('другий блок без flags',
    Block(0, V3) + 'processor'#9': 1'#10#10, 'cpuinfo.flags-incomplete');
  ExpectRefusal('processor лише в частини блок╕в',
    Block(0, V3) + 'flags'#9': ' + V3 + #10#10,
    'cpuinfo.processor-block-incomplete');
  ExpectRefusal('к╕лька блок╕в без processor',
    'flags'#9': ' + V3 + #10#10'flags'#9': ' + V3 + #10#10,
    'cpuinfo.processor-block-incomplete');
  { CRLF ╕ хв╕ст без порожнього рядка не ламають розб╕р. }
  ExpectLevel('CRLF', 'processor'#9': 0'#13#10'flags'#9': ' + V2 + #13#10, 2);
end;

procedure TestFile;
var
  Dir, Path, Err: string;
  L: Byte;
  F: TextFile;
begin
  Dir := IncludeTrailingPathDelimiter(GetTempDir) + 'bazar_cpu_isa_' +
    IntToStr(GetProcessID);
  if DirectoryExists(Dir) then
  begin
    Check(False, 'тимчасова тека вже ╕сну╓, не ч╕паю: ' + Dir);
    Exit;
  end;
  ForceDirectories(Dir);
  try
    Path := Dir + PathDelim + 'cpuinfo';
    Check(not DetectCpuIsaLevel(Path, L, Err),
      'в╕дсутн╕й файл ма╓ в╕дмовляти');
    Check(L = 0, 'в╕дсутн╕й файл: р╕вень 0');
    Check(Err <> '', 'в╕дсутн╕й файл: ╓ причина');
{$IFDEF LINUX}
{$IFDEF CPUX86_64}
    Check(Pos('cpuinfo.unreadable:', Err) = 1,
      'в╕дсутн╕й файл: код cpuinfo.unreadable, отримано: ' + Err);
    AssignFile(F, Path);
    Rewrite(F);
    Write(F, Block(0, SKYLAKE), Block(1, SKYLAKE));
    CloseFile(F);
    Check(DetectCpuIsaLevel(Path, L, Err) and (L = 3),
      'файл з╕ Skylake да╓ v3: ' + Err + ' L=' + IntToStr(L));
{$ENDIF}
{$ENDIF}
  finally
    DeleteFile(Path);
    RemoveDir(Dir);
  end;
end;

begin
  Failures := 0;
  Total := 0;
  TestLevels;
  TestEachFeature;
  TestTokens;
  TestBaseline;
  TestBlocks;
  TestFile;
  WriteLn('перев╕рок: ', Total, ', невдач: ', Failures);
  if Failures = 0 then
    WriteLn('BAZAR_CPU_ISA_SELFTEST_OK')
  else
  begin
    WriteLn('BAZAR_CPU_ISA_SELFTEST_FAIL');
    Halt(1);
  end;
end.
