{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Два виклики GenerateElfModules в одному процесі: стан таблиці Routines не
  має перетікати з попередньої компіляції.

  `ResultByRef` ставила лише гілка функції, а таблиця Routines між модулями
  й між викликами GenerateElfModules не чиститься. Процедура без результату,
  якій дістався слот по функції з результатом-записом (або ShortString),
  успадковувала `ResultByRef = True` і відмовляла `ceUnsupported` на
  перевірці cdecl - хоч результату в неї немає взагалі. Саме так звіт
  корпусу ядра показував `wsm.kernel_irq.pas:27` ceUnsupported для
  `wsm.kernel_input.pas` після `wsm.kernel_hw.pas`, хоч окремо
  `wsm.kernel_irq.pas` проходив.

  Тут обидві програми компілюються в одному процесі: перша оголошує функцію
  з результатом-записом (слот 0, `ResultByRef = True`), друга - процедуру
  `cdecl` без результату, і вона стає на той самий слот 0. }
program kistochka_codegen_reuse_selftest;

{$mode fpc}{$H-}{$J-}{$modeswitch out}{$modeswitch result}{$CODEPAGE UTF8}

uses
  kistochka_ast, kistochka_parser, kistochka_codegen;

const
  RecordResultProgram: PChar =
    'program RecordResult;' + #10 +
    'type TPoint = record X, Y: LongInt; end;' + #10 +
    'function Make: TPoint;' + #10 +
    'begin' + #10 +
    '  Make.X := 1;' + #10 +
    '  Make.Y := 2;' + #10 +
    'end;' + #10 +
    'var P: TPoint;' + #10 +
    'begin' + #10 +
    '  P := Make;' + #10 +
    'end.' + #10;

  CdeclProcedureProgram: PChar =
    'program CdeclProc;' + #10 +
    'procedure Touch; cdecl;' + #10 +
    'begin' + #10 +
    'end;' + #10 +
    'begin' + #10 +
    '  Touch;' + #10 +
    'end.' + #10;

var
  ReuseChecks, ReuseFailures: LongInt;
  { Арена AST і образ - на рівні програми, не в рамці: TAstArena - три
    мегабайти вузлів, а рамка такого не тримає (ceTooLarge). Так само робить
    і kistochka_kernel_report.pas. }
  ReuseArena: TAstArena;
  ReuseModules: TModuleList;
  ReuseImage: TImage;

procedure CheckCase(const Name: PChar; Ok: Boolean);
begin
  Inc(ReuseChecks);
  if Ok then
    WriteLn('PASS: ', Name)
  else
  begin
    Inc(ReuseFailures);
    WriteLn('FAIL: ', Name);
  end;
end;

function SourceLen(S: PChar): LongInt;
begin
  Result := 0;
  while S[Result] <> #0 do
    Inc(Result);
end;

{ Синтетична програма з одного модуля - той самий шлях, яким звіт корпусу й
  драйвер кличуть backend. }
function CompileOnce(Source: PChar; out ReuseError: TCodeError;
  out ReuseErrorOffset: LongInt): Boolean;
var
  ReuseRoot: TAstNodeId;
  ReuseParseError: TParseError;
  ReuseImageLen, ReuseErrorModule: LongInt;
begin
  Result := False;
  ReuseError := ceNone;
  ReuseErrorOffset := 0;
  if not ParseSourceWithAst(Source, SourceLen(Source), ReuseArena, ReuseRoot, ReuseParseError) then
    Exit;
  FillChar(ReuseModules, SizeOf(ReuseModules), 0);
  ReuseModules[0].Source := Source;
  ReuseModules[0].SourceLength := SourceLen(Source);
  ReuseModules[0].Arena := @ReuseArena;
  ReuseModules[0].Root := ReuseRoot;
  Result := GenerateElfModules(ReuseModules, 1, ReuseImage, ReuseImageLen, ReuseError,
    ReuseErrorOffset, ReuseErrorModule);
end;

var
  ReuseError: TCodeError;
  ReuseErrorOffset: LongInt;

begin
  ReuseChecks := 0;
  ReuseFailures := 0;
  { Слот 0 - функція з результатом-записом: ResultByRef стає True. }
  CheckCase('функція з результатом-записом компілюється',
    CompileOnce(RecordResultProgram, ReuseError, ReuseErrorOffset));
  { Той самий процес, той самий слот 0 - уже процедура cdecl. }
  CheckCase('процедура cdecl після неї в тому самому процесі компілюється',
    CompileOnce(CdeclProcedureProgram, ReuseError, ReuseErrorOffset));
  { І ще раз: слот 0 знову дістається функції, і знову процедурі. }
  CheckCase('повторна компіляція функції з результатом-записом',
    CompileOnce(RecordResultProgram, ReuseError, ReuseErrorOffset));
  CheckCase('повторна компіляція процедури cdecl',
    CompileOnce(CdeclProcedureProgram, ReuseError, ReuseErrorOffset));
  WriteLn('Checks: ', ReuseChecks, ', failures: ', ReuseFailures);
  if ReuseFailures <> 0 then
    Halt(1);
end.
