{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Самотест bazar_cpu_isa: спільний рівень x86-64 з /proc/cpuinfo.

  Замінює видалений Python-тест tests/test_cpu_isa.py: ті самі правила
  (рівні накопичувальні, відсутній baseline це невідомо, а не v1, перетин
  по всіх блоках CPU, неповні дані відхиляються), але на FPC.
}
program bazar_cpu_isa_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, bazar_cpu_isa, cwstring, wsm_utf8_locale;

const
  V1 = 'sse2 lm';
  V2 = V1 + ' cx16 lahf_lm popcnt pni ssse3 sse4_1 sse4_2';
  V3 = V2 + ' avx avx2 bmi1 bmi2 f16c fma abm movbe xsave';
  V4 = V3 + ' avx512f avx512bw avx512cd avx512dq avx512vl';
  { Skylake i5-6400 (профіль власника): AVX2, FMA, BMI2, без AVX-512. }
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
  Check(Got = Want, Name + ': рівень ' + IntToStr(Got) + ', очікувався ' +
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
  Check(not Ok, Name + ': має бути відмова');
  Check(L = 0, Name + ': рівень при відмові має бути 0, а не ' + IntToStr(L));
  Check(Pos(Code + ':', Err) = 1, Name + ': код ' + Code + ', отримано: ' + Err);
end;

procedure TestLevels;
begin
  ExpectLevel('v1', Block(0, V1), 1);
  ExpectLevel('v2', Block(0, V2), 2);
  ExpectLevel('v3', Block(0, V3), 3);
  ExpectLevel('v4', Block(0, V4), 4);
  { Бракує одного ознаки рівня: рівень нижчий, а не "майже v2". }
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
  { Рівні накопичувальні: самі AVX-512 без v2/v3 не роблять машину v4. }
  ExpectLevel('самі avx512 це v1',
    Block(0, V1 + ' avx512f avx512bw avx512cd avx512dq avx512vl'), 1);
  ExpectLevel('Skylake i5-6400 це v3', Block(0, SKYLAKE), 3);
end;

{ Кожна ознака рівня обов'язкова: без будь-якої одної рівень падає на один. }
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
  { У FPC mode немає try..finally (#3417): списки звільняються в кінці. }
  begin
    for Level := 2 to 4 do
    begin
      Base.Delimiter := ' ';
      Base.StrictDelimiter := True;
      Base.DelimitedText := Sets[Level - 1];
      Added.Delimiter := ' ';
      Added.StrictDelimiter := True;
      Added.DelimitedText := Sets[Level];
      { Лишаємо лише ознаки, яких нема в нижчому рівні. }
      for I := Added.Count - 1 downto 0 do
        if Base.IndexOf(Added[I]) >= 0 then
          Added.Delete(I);
      Check(Added.Count >= 5, 'рівень ' + IntToStr(Level) + ' додає ознаки');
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
          'без ' + Added[I] + ' рівень ' + IntToStr(Level) + ' падає до ' +
          IntToStr(Level - 1) + ' (' + Err + ')');
      end;
    end;
  end;
  Rest.Free;
  Added.Free;
  Base.Free;
end;

procedure TestTokens;
begin
  ExpectLevel('регістр ознак не важливий', Block(0, 'SSE2 LM'), 1);
  ExpectLevel('повтори й табуляції', Block(0, 'sse2'#9'sse2   lm'#9), 1);
  { Ключ "vmx flags" це не "flags": його ознаки не рахуються. }
  ExpectLevel('vmx flags не підміняє flags',
    'processor'#9': 0'#10'flags'#9': ' + V2 + #10 +
    'vmx flags'#9': ' + V3 + #10#10, 2);
  { Перше "flags" у блоці виграє. }
  ExpectLevel('друге flags у блоці ігнорується',
    'processor'#9': 0'#10'flags'#9': ' + V2 + #10 +
    'flags'#9': ' + V4 + #10#10, 2);
  { Підрядок не збігається з ознакою: sse2x не є sse2. }
  ExpectRefusal('ознака з довшою назвою це не ознака',
    Block(0, 'sse2x lmx'), 'cpuinfo.baseline-incomplete');
end;

procedure TestBaseline;
begin
  ExpectRefusal('без sse2 і lm', Block(0, 'sse fpu'),
    'cpuinfo.baseline-incomplete');
  ExpectRefusal('sse2 без lm (не x86-64)', Block(0, 'sse2'),
    'cpuinfo.baseline-incomplete');
  ExpectRefusal('lm без sse2', Block(0, 'lm'),
    'cpuinfo.baseline-incomplete');
end;

procedure TestBlocks;
begin
  { Перетин по всіх процесорах: гібридна/неоднорідна система. }
  ExpectLevel('перетин: v3 і v2 дають v2',
    Block(0, V3) + Block(1, V2), 2);
  ExpectLevel('перетин: v4, v3, v1 дають v1',
    Block(0, V4) + Block(1, V3) + Block(2, V1), 1);
  ExpectLevel('однакові блоки зберігають рівень',
    Block(0, V3) + Block(1, V3) + Block(2, V3) + Block(3, V3), 3);
  { Один блок без processor допустимий: старі ядра, вирізаний вивід. }
  ExpectLevel('один блок без processor',
    'flags'#9': ' + V2 + #10, 2);
  ExpectRefusal('порожній текст', '', 'cpuinfo.empty');
  ExpectRefusal('лише порожні рядки', #10#10'   '#10, 'cpuinfo.empty');
  ExpectRefusal('блок без flags',
    'processor'#9': 0'#10'vendor_id'#9': GenuineIntel'#10#10,
    'cpuinfo.flags-incomplete');
  ExpectRefusal('порожній flags',
    'processor'#9': 0'#10'flags'#9': '#10#10, 'cpuinfo.flags-incomplete');
  ExpectRefusal('другий блок без flags',
    Block(0, V3) + 'processor'#9': 1'#10#10, 'cpuinfo.flags-incomplete');
  ExpectRefusal('processor лише в частини блоків',
    Block(0, V3) + 'flags'#9': ' + V3 + #10#10,
    'cpuinfo.processor-block-incomplete');
  ExpectRefusal('кілька блоків без processor',
    'flags'#9': ' + V3 + #10#10'flags'#9': ' + V3 + #10#10,
    'cpuinfo.processor-block-incomplete');
  { CRLF і хвіст без порожнього рядка не ламають розбір. }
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
    Check(False, 'тимчасова тека вже існує, не чіпаю: ' + Dir);
    Exit;
  end;
  ForceDirectories(Dir);
  begin
    Path := Dir + PathDelim + 'cpuinfo';
    Check(not DetectCpuIsaLevel(Path, L, Err),
      'відсутній файл має відмовляти');
    Check(L = 0, 'відсутній файл: рівень 0');
    Check(Err <> '', 'відсутній файл: є причина');
{$IFDEF LINUX}
{$IFDEF CPUX86_64}
    Check(Pos('cpuinfo.unreadable:', Err) = 1,
      'відсутній файл: код cpuinfo.unreadable, отримано: ' + Err);
    Assign(F, Path);
    Rewrite(F);
    Write(F, Block(0, SKYLAKE), Block(1, SKYLAKE));
    Close(F);
    Check(DetectCpuIsaLevel(Path, L, Err) and (L = 3),
      'файл зі Skylake дає v3: ' + Err + ' L=' + IntToStr(L));
{$ENDIF}
{$ENDIF}
  end;
  DeleteFile(Path);
  RemoveDir(Dir);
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
  WriteLn('перевірок: ', Total, ', невдач: ', Failures);
  if Failures = 0 then
    WriteLn('BAZAR_CPU_ISA_SELFTEST_OK')
  else
  begin
    WriteLn('BAZAR_CPU_ISA_SELFTEST_FAIL');
    Halt(1);
  end;
end.
