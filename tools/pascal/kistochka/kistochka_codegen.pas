{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  п⌠п╣пҐп╣я─п╟я┌п╬я─ п╨п╬пЄя┐ п я√я│я┌п╬я┤п╨п╦: пЇ пЄп╣я─п╣п╡п╟ п©я─п╬пЁя─п╟п╪п╦ п╬пЄя─п╟пЇя┐ п╡п╦п╨п╬пҐя┐п╡п╟пҐп╦п╧ ELF64 пЄп╩я▐
  Linux x86-64. п▒п╣пЇ п╟я│п╣п╪п╠п╩п╣я─п╟, п╩я√пҐп╨п╣я─п╟, RTL я√ libc.

  п÷я─п╦п╧п╪п╟я■:
  - я┌п╦п©п╦ Byte, Word, LongWord, QWord, ShortInt, SmallInt, LongInt (Integer),
    Int64, Boolean, Char; const-я│п╣п╨я├я√я≈ пЇ п╬п╠я┤п╦я│п╩я▌п╡п╟пҐп╦п╪п╦ п╨п╬пҐя│я┌п╟пҐя┌п╟п╪п╦;
  - begin..end, п©я─п╦я│п╡п╬я■пҐпҐя▐, if, while, for (to/downto), repeat, case я√пЇ
    пЄя√п╟п©п╟пЇп╬пҐп╟п╪п╦ я┌п╟ else, Halt, Exit, Inc, Dec;
  - п╡п╦я─п╟пЇп╦: + - * div mod, and or xor not shl shr, п©п╬я─я√п╡пҐя▐пҐпҐя▐, Ord, Chr;
  - п©я─п╬я├п╣пЄя┐я─п╦ п╧ я└я┐пҐп╨я├я√я≈ пЇ п©п╟я─п╟п╪п╣я┌я─п╟п╪п╦ (пЇп╟ пЇпҐп╟я┤п╣пҐпҐя▐п╪, const, var), п╩п╬п╨п╟п╩я▄пҐп╦п╪п╦
    пЇп╪я√пҐпҐп╦п╪п╦, Result я√ я─п╣п╨я┐я─я│я√я■я▌.

  п▓п╦п╨п╩п╦п╨ я│п╡я√п╧: п╟я─пЁя┐п╪п╣пҐя┌п╦ п╨п╩п╟пЄя┐я┌я▄я│я▐ п╡ я│я┌п╣п╨ пЇп╩я√п╡п╟ пҐп╟п©я─п╟п╡п╬, rbp - я─п╟п╪п╨п╟
  п©я√пЄп©я─п╬пЁя─п╟п╪п╦, r15 - пЁп╩п╬п╠п╟п╩я▄пҐя√ пЇп╪я√пҐпҐя√, я─п╣пЇя┐п╩я▄я┌п╟я┌ я└я┐пҐп╨я├я√я≈ п╡ rax. п п╬пІпҐп╟ пЇп╪я√пҐпҐп╟
  пЇп╟п╧п╪п╟я■ 8 п╠п╟п╧я┌я√п╡; я┤п╦я┌п╟я■я┌я▄я│я▐ п╧ п©п╦я┬п╣я┌я▄я│я▐ я┬п╦я─п╦пҐп╬я▌ я│п╡п╬пЁп╬ я┌п╦п©я┐.

  п░я─п╦я└п╪п╣я┌п╦п╨п╟ я▐п╨ я┐ FPC пҐп╟ x86-64: я├я√п╩я√ п╬п╠я┤п╦я│п╩я▌я▌я┌я▄я│я▐ п╡ 64 п╠я√я┌п╟я┘ пЇя√ пЇпҐп╟п╨п╬п╪, я┐
  пЇп╪я√пҐпҐя┐ п©п╬я┌я─п╟п©п╩я▐я▌я┌я▄ п╪п╬п╩п╬пЄя┬я√ п╠я√я┌п╦ я≈я≈ я┌п╦п©я┐. п▓п╦пҐя▐я┌п╬п╨ - shl/shr: FPC пЇя│я┐п╡п╟я■ п╡
  я─п╬пЇя─я▐пЄпҐп╬я│я┌я√ я┌п╦п©я┐, я┌п╬п╪я┐ п╡п╬пҐп╦ п©я─п╦п╧п╪п╟я▌я┌я▄я│я▐ п╩п╦я┬п╣ пЄп╩я▐ 32- я√ 64-п╠я√я┌пҐп╦я┘ п╬п©п╣я─п╟пҐпЄя√п╡
  я┌п╟ я│я┌п╟п╩п╦я┘ п╩я√я┤п╦п╩я▄пҐп╦п╨я√п╡. п■я√п╩п╣пҐпҐя▐ пҐп╟ пҐя┐п╩я▄ пЇп╟п╡п╣я─я┬я┐я■ пЇ п╨п╬пЄп╬п╪ 200.

  пёя│п╣, я┴п╬ пҐп╣ п©п╣я─п╣п╡я√я─п╣пҐп╬ п©я─п╬я┌п╦ FPC, п╡я√пЄя┘п╦п╩я▐я■я┌я▄я│я▐: п╨я─п╟я┴п╣ п╡я√пЄп╪п╬п╡п╟, пҐя√пІ я┌п╦я┘п╬
  пҐп╣п©я─п╟п╡п╦п╩я▄пҐп╟ п©я─п╬пЁя─п╟п╪п╟.
}
{$mode fpc}{$H-}{$J-}{$modeswitch out}{$modeswitch result}{$CODEPAGE UTF8}
unit kistochka_codegen;

interface

uses
  kistochka_ast;

const
  { п═п╬пЇп╪я√я─ п╬п╠я─п╟пЇя┐, я▐п╨п╦п╧ п╨п╬пЄп╬пЁп╣пҐп╣я─п╟я┌п╬я─ п╠я┐пЄя┐я■ п╡ п©п╟п╪'я▐я┌я√: п╬пЄп╦пҐ п╠п╟п╧я┌ пҐп╟ п╠п╟п╧я┌
    п╨п╬пЄя┐. TImage я┐ пЄя─п╟п╧п╡п╣я─я√ - я─я√п╡пҐп╬ я├п╣п╧ п╪п╟я│п╦п╡, я┌п╬пІ я│я┌п╟п╩п╟ пЇп╟пЄп╟я■ я√ я│я┌п╟я┌п╦я┤пҐп╦п╧
    п╠я┐я└п╣я─ kistochka.lpr.
    п▒я┐п╩п╬ 262144 (256 п п▒). п║п╟п╪п╬пЇп╠я√я─ я│п╟п╪п╬пЁп╬ пЄя─п╟п╧п╡п╣я─п╟ п╡п©п╦я─п╟я■я┌я▄я│я▐ я│п╟п╪п╣ п╡ я├п╣
    я┤п╦я│п╩п╬: п╬п╠я─п╟пЇ я│я▐пЁп╟я■ п╪я√пІ 266240 я√ 268288 п╠п╟п╧я┌я√п╡ (Б┴┬267 п п▒, пЇп╟п╪я√я─я▐пҐп╬
    п╠я√я│п╣п╨я├я√я■я▌ пҐп╟ пЁя√п╩я├я√ п╡п╨п╩п╟пЄп╣пҐп╦я┘ п©я√пЄп©я─п╬пЁя─п╟п╪ #2632 - пЇ 268288 п╨п╬п╪п©я√п╩я▐я├я√я▐
    п©я─п╬я┘п╬пЄп╦я┌я▄, пЇ 266240 я┴п╣ п╡я√пЄп╪п╬п╡п╩я▐я■ ceTooLarge пҐп╟ kistochka_codegen.pas).
    1048576 (1 п°п▒) - п╪п╟п╧пІп╣ п╡я┤п╣я┌п╡п╣я─п╬ п╠я√п╩я▄я┬п╣ пЇп╟ пЇп╟п╪я√я─я▐пҐп╣, я┴п╬п╠ пҐп╟я│я┌я┐п©пҐп╦п╧ я─я√я│я┌
    п╨п╬пЄп╬пЁп╣пҐп╣я─п╟я┌п╬я─п╟ пҐп╣ п╡п©п╦я─п╟п╡я│я▐ п╡ я┌я┐ я│п╟п╪я┐ п╪п╣пІя┐ пЇпҐп╬п╡я┐. пія√пҐп╟ - 1 п°п▒ я│я┌п╟я┌п╦я┤пҐп╬я≈
    п©п╟п╪'я▐я┌я√ пЄя─п╟п╧п╡п╣я─п╟; п©п╬я─я┐я┤ я┐пІп╣ п╩п╣пІп╦я┌я▄ п©я┐п╩ п╟я─п╣пҐ пҐп╟ 50331648 п╠п╟п╧я┌я√п╡, я┌п╬пІ
    я├п╣ пҐп╣ я┌п╟ п╡п╣п╩п╦я┤п╦пҐп╟, я▐п╨я┐ п╡п╟я─я┌п╬ п╣п╨п╬пҐп╬п╪п╦я┌п╦.
    п°п╣пІп╟ п╩п╦я┬п╟я■я┌я▄я│я▐ я▐п╡пҐп╬я▌: п©п╣я─п╣п╡п╦я┴п╣пҐпҐя▐ пЄп╟я■ ceTooLarge, п╟ пҐп╣ я┌п╦я┘п╣ п╬п╠я─я√пЇп╟пҐпҐя▐. }
  KISTOCHKA_MAX_IMAGE = 1048576;
  KISTOCHKA_MAX_VARIABLES = 512;
  { п°п╣пІп╟ п©я√пЄп©я─п╬пЁя─п╟п╪ п╬пЄпҐп╬пЁп╬ я▌пҐя√я┌п╟. п║п╟п╪п╣ п╬пЄпҐп╬пЁп╬: я┐ я┌п╟п╠п╩п╦я├я√ п╩п╣пІп╟я┌я▄
    п©я√пЄп©я─п╬пЁя─п╟п╪п╦ п╡я│я√я┘ п╪п╬пЄя┐п╩я√п╡ (пҐп╟ пҐп╦я┘ п©п╬я│п╦п╩п╟я▌я┌я▄я│я▐ п╡п╦п╨п╩п╦п╨п╦), п╟п╩п╣
    я─п╟я┘я┐я▌я┌я▄я│я▐ п╡п╬пҐп╦ п╬п╨я─п╣п╪п╬ п©п╬ п╪п╬пЄя┐п╩я▌. }
  KISTOCHKA_MAX_ROUTINES = 256;
  { п║п╨я√п╩я▄п╨п╦ п©я√пЄп©я─п╬пЁя─п╟п╪ я┐п╪я√я┴п╟я■ я┌п╟п╠п╩п╦я├я▐ пҐп╟ п╡п╣я│я▄ п©я─п╬пЁя√пҐ. п²п╟п╧п╠я√п╩я▄я┬п╦п╧ я▌пҐя√я┌
    п╨п╬п╪п©я√п╩я▐я┌п╬я─п╟ п╡п©п╦я─п╟я■я┌я▄я│я▐ п╡ 256, п╟ п╪п╬пЄя┐п╩я√п╡ я┐ пЇп╠я√я─я├я√ пЄп╬ 32 - 1024 пЄп╟я■
    пЇп╟п©п╟я│ я√ п╩п╦я┬п╟я■я┌я▄я│я▐ я▐п╡пҐп╬я▌ п╪п╣пІп╣я▌, п╟ пҐп╣ "я│п╨я√п╩я▄п╨п╦ п╡п╩я√пЇп╣". }
  KISTOCHKA_MAX_TOTAL_ROUTINES = 1024;
  KISTOCHKA_MAX_LOCALS = 256;
  KISTOCHKA_MAX_PARAMETERS = 16;
  { п║п╨я√п╩я▄п╨п╦ п╟я─пЁя┐п╪п╣пҐя┌я√п╡ System V п©п╣я─п╣пЄп╟я■ п╡ я─п╣пЁя√я│я┌я─п╟я┘: rdi, rsi, rdx, rcx, r8, r9.
    п▒я√п╩я▄я┬п╣ - я┐пІп╣ я│я┌п╣п╨, п╟ п╧п╬пЁп╬ п я√я│я┌п╬я┤п╨п╟ пЄп╩я▐ cdecl пҐп╣ я─п╬пЇп╨п╩п╟пЄп╟я■. }
  KISTOCHKA_CDECL_MAX_REGISTERS = 6;
  KISTOCHKA_MAX_MODULES = 32;
  { п║п╨я√п╩я▄п╨п╦ я─я√п╡пҐя√п╡ п╡п╨п╩п╟пЄп╣пҐп╬я│я┌я√ п©я√пЄп©я─п╬пЁя─п╟п╪ п я√я│я┌п╬я┤п╨п╟ я─п╬пЇя─я√пЇпҐя▐я■. п⌠п╩п╦п╠я┬п╣ -
    п╡я√пЄп╪п╬п╡п╟, п╟ пҐп╣ я┌п╦я┘п╬ я┘п╦п╠пҐп╟ п╩п╟пҐп╨п╟. }
  KISTOCHKA_MAX_STATIC_DEPTH = 8;

type
  TCodeError = (
    ceNone,
    ceNotProgram,
    ceUnsupported,
    ceUnknownName,
    ceDuplicateName,
    ceTypeMismatch,
    ceNumberRange,
    ceTooLarge
  );

  TImage = array[0..KISTOCHKA_MAX_IMAGE - 1] of Byte;

type
  TCodeTarget = (ctLinux, ctUefi);

  TModule = record
    Source: PChar;
    SourceLength: LongInt;
    Arena: PAstArena;
    Root: TAstNodeId;
  end;

  TModuleList = array[0..KISTOCHKA_MAX_MODULES - 1] of TModule;
  PModuleList = ^TModuleList;

{ п²п╟я│я┌я┐п©пҐп╣ я√п╪'я▐ пЇ я─п╣я┤п╣пҐпҐя▐ uses; Cursor - пЇя│я┐п╡ я┐ я┌п╣п╨я│я┌я√, п©п╬я┤п╦пҐп╟я┌п╦ пЇ 0.
  п÷п╬п╡п╣я─я┌п╟я■ False, п╨п╬п╩п╦ я√п╪п╣пҐ п╠я√п╩я▄я┬п╣ пҐп╣п╪п╟. }
function NextUsedUnit(Source: PChar; SourceLength: LongInt;
  var Cursor: LongInt; out NameOffset, NameLength: LongInt;
  out Qualified: Boolean): Boolean;

{ пія√п╩я▄: Linux x86-64 (ELF, я┌п╦п©п╬п╡п╬) я┤п╦ UEFI x86-64 (PE32+ EFI-пЇп╟я│я┌п╬я│я┐пҐп╬п╨). }
procedure SetCodeTarget(Target: TCodeTarget);

{ пёя│я√ п╪п╬пЄя┐п╩я√: я│п©п╣я─я┬я┐ units я┐ п©п╬я─я▐пЄп╨я┐ пЇп╟п╩п╣пІпҐп╬я│я┌п╣п╧, п╬я│я┌п╟пҐпҐя√п╪ - program. }
function GenerateElfModules(var Modules: TModuleList; Count: LongInt;
  var Image: TImage; out ImageLength: LongInt; out Error: TCodeError;
  out ErrorOffset, ErrorModule: LongInt): Boolean;

function GenerateElf(Source: PChar; SourceLength: LongInt;
  var Arena: TAstArena; Root: TAstNodeId; var Image: TImage;
  out ImageLength: LongInt; out Error: TCodeError;
  out ErrorOffset: LongInt): Boolean;

implementation

uses
  kistochka_lexer;

const
  { п≈п╟пЁп╬п╩п╬п╡п╬п╨ ELF п©п╩я▌я│ пЄп╡п╟ п╬п©п╦я│п╦ я│п╣пЁп╪п╣пҐя┌я√п╡: 64 + 2 x 56 = 176. п■п╡п╟
    я│п╣пЁп╪п╣пҐя┌п╦ п©п╬я┌я─я√п╠пҐя√, я┴п╬п╠ п╨п╬пЄ п╩п╦я┬п╟п╡я│я▐ R|X, п╟ .bss п╠я┐п╡ п╬п╨я─п╣п╪п╦п╪ R|W -
    п╬пЄп╦пҐ я│п©я√п╩я▄пҐп╦п╧ я│п╣пЁп╪п╣пҐя┌ пЇп╪я┐я│п╦п╡ п╠п╦ пЇя─п╬п╠п╦я┌п╦ п╡п╣я│я▄ п╬п╠я─п╟пЇ R|W|X. }
  LinuxHeaderSize = 176;
  UefiHeaderSize = $200;
  LoadAddress = QWord($400000);
  MaxCaseLabels = 256;
  MaxLoops = 64;
  MaxBreakJumps = 256;
  MaxDescs = 512;
  MaxFields = 1024;
  MaxUserTypes = 256;
  MaxSigs = 64;
  MaxAggregate = 4194304;
  { п°п╣пІп╟ я│я┌п╟я┌п╦я┤пҐп╬пЁп╬ п╪п╟я│п╦п╡я┐ - п╬п╨я─п╣п╪п╬ п╡я√пЄ MaxAggregate. п⌠п╩п╬п╠п╟п╩я▄пҐя√ пЇп╪я√пҐпҐя√ п╡
    Linux п╩п╣пІп╟я┌я▄ я┐ .bss п╬п╠я─п╟пЇя┐, п╟ пҐп╣ п╡ я─п╟п╪я├я√, я┌п╬пІ 4 п°п▒ я┌я┐я┌ пҐп╣ п©я─п╬ я│я┌п╣п╨:
    я│я┌п╣п╩я▐ .bss - я├п╣ я┌п╣, я┴п╬ п╡п╩п╟пЇп╦я┌я▄ я┐ п╡п╩п╟я│пҐп╣ пЇп╬п╠я─п╟пІп╣пҐпҐя▐ пҐп╟ пЄп╦я│п╨я┐ (пҐя┐п╩я▄п╬п╡я√
    я│я┌п╬я─я√пҐп╨п╦ я▐пЄя─п╬ пҐп╣ пЇп╠п╣я─я√пЁп╟я■). 64 п°п▒ я√пЇ пЇп╟п©п╟я│п╬п╪ п©п╬п╨я─п╦п╡п╟я▌я┌я▄ п©я┐п╩ п╟я─п╣пҐ
    пЄя─п╟п╧п╡п╣я─п╟ (16 x 3 145 728 = 50 331 648 п╠п╟п╧я┌я√п╡). }
  MaxStaticAggregate = 67108864;
  { п°п╣пІп╟ п╡я│я√я┘ пЁп╩п╬п╠п╟п╩я▄пҐп╦я┘ пЇп╪я√пҐпҐп╦я┘ п©я─п╬пЁя─п╟п╪п╦ я─п╟пЇп╬п╪ - я┌п╣ я│п╟п╪п╣ .bss. }
  MaxGlobals = 67108864;
  MaxFrame = 4194304;
  MaxPoolBytes = 65536;
  MaxPoolFixups = 1024;
  MaxInitThunks = 256;
  MaxCallFixups = 8192;

type
  TTypeId = (ttNone, ttByte, ttWord, ttLongWord, ttQWord, ttShortInt,
    ttSmallInt, ttLongInt, ttInt64, ttBoolean, ttChar);

  { п п╩п╟я│ пЇпҐп╟я┤п╣пҐпҐя▐ п╡п╦я─п╟пЇя┐: пЇпҐп╟п╨п╬п╡п╣ я├я√п╩п╣ (я┐ 64 п╠я√я┌п╟я┘), QWord, Boolean, Char. }
  TClass = (ecS, ecU, ecB, ecC, ecP);

  TExpr = record
    Cls: TClass;
    { п═п╬пЇя─я▐пЄпҐя√я│я┌я▄ я┌п╦п©я┐; 0 пЄп╩я▐ я│я┌п╟п╩п╬я≈ п╠п╣пЇ я┌п╦п©я┐. }
    Bits: LongInt;
    { п▒п╣пЇпЇпҐп╟п╨п╬п╡п╦п╧ я┤п╦ п╪п╟п╩п╦п╧ я┌п╦п©: Byte, Word, LongWord, ShortInt, SmallInt. }
    Narrow: Boolean;
    IsConst: Boolean;
    Value: Int64;
    TypeId: TTypeId;
    { п■п╩я▐ ecP - я┌п╦п© п╡п╨п╟пЇя√п╡пҐп╦п╨п╟ (-1 - nil, я│я┐п╪я√я│пҐп╦п╧ пЇ п╠я┐пЄя▄-я▐п╨п╦п╪). }
    Desc: LongInt;
  end;

  { п■п╣ п╩п╣пІп╦я┌я▄ пЇпҐп╟я┤п╣пҐпҐя▐: пЁп╩п╬п╠п╟п╩я▄пҐп╣ [r15], я─п╟п╪п╨п╟ [rbp], п╟пЄя─п╣я│п╟ п╡ я─п╟п╪я├я√ п╟п╠п╬
    я─п╟п╪п╨п╟ п╬п╠п╡я√пЄпҐп╬я≈ п©я√пЄп©я─п╬пЁя─п╟п╪п╦ (я│я┌п╟я┌п╦я┤пҐп╟ п╩п╟пҐп╨п╟; я│п╨я√п╩я▄п╨п╦ п╨я─п╬п╨я√п╡ - Level). }
  TPlace = (plGlobal, plFrame, plReference, plStatic);

  TSymbol = record
    { п░пЄя─п╣я│п╟ я√п╪п╣пҐя√ п╡ я┌п╣п╨я│я┌я√ я│п╡п╬пЁп╬ п╪п╬пЄя┐п╩я▐. }
    Offset: PtrInt;
    Length: LongInt;
    { п°п╬пЄя┐п╩я▄, я┐ я▐п╨п╬п╪я┐ я√п╪'я▐ п╬пЁп╬п╩п╬я┬п╣пҐп╬: я┌п╣ я│п╟п╪п╣ я√п╪'я▐ п╡ я√пҐя┬п╬п╪я┐ п╪п╬пЄя┐п╩я√ - я√пҐя┬п╣
      я√п╪'я▐, я▐п╨ я┐ FPC. }
    Module: LongInt;
    IsConst: Boolean;
    Place: TPlace;
    Displacement: LongInt;
    { п║п╨я√п╩я▄п╨п╦ я│я┌п╟я┌п╦я┤пҐп╦я┘ п╩п╟пҐп╬п╨ п©я─п╬п╧я┌п╦ пЄп╬ я─п╟п╪п╨п╦, пЄп╣ п╩п╣пІп╦я┌я▄ пЇпҐп╟я┤п╣пҐпҐя▐:
      0 - п╡п╩п╟я│пҐп╟ я─п╟п╪п╨п╟, 1 - я─п╟п╪п╨п╟ п╠п╣пЇп©п╬я│п╣я─п╣пЄпҐя▄п╬пЁп╬ п╠п╟я┌я▄п╨п╟. }
    Level: LongInt;
    TypeId: TTypeId;
    ReadOnly: Boolean;
    ConstExpr: TExpr;
    Desc: LongInt;
  end;

  TRoutine = record
    Offset: PtrInt;
    Length: LongInt;
    { п°п╬пЄя┐п╩я▄, я┐ я▐п╨п╬п╪я┐ п©я√пЄп©я─п╬пЁя─п╟п╪я┐ п╬пЁп╬п╩п╬я┬п╣пҐп╬. }
    Module: LongInt;
    Position: LongInt;
    IsFunction: Boolean;
    ResultType: TTypeId;
    ResultDesc: LongInt;
    ParameterCount: LongInt;
    { assembler; nostackframe: п╟я─пЁя┐п╪п╣пҐя┌п╦ п╡ rdi, rsi, rdx, rcx, r8, r9 (System V), я─п╣пЇя┐п╩я▄я┌п╟я┌ п╡ rax. }
    IsAsm: Boolean;
    { п·пЁп╬п╩п╬я┬п╣пҐп╟ forward, я┌я√п╩п╟ я┴п╣ пҐп╣п╪п╟: Position = -1, п╡п╦п╨п╩п╦п╨п╦ я┤п╣п╨п╟я▌я┌я▄ пҐп╟ п╡п╦п©я─п╟п╡п╩п╣пҐпҐя▐. }
    IsForward: Boolean;
    { п≈п╟пЁп╬п╩п╬п╡п╬п╨ пЇп╟я─п╣я■я│я┌я─я┐п╡п╟п╡ п©я─п╬я┘я√пЄ пЇп╟пЁп╬п╩п╬п╡п╨я√п╡; я┌я√п╩п╬ я┴п╣ пҐп╣ пЇпЁп╣пҐп╣я─п╬п╡п╟пҐп╣.
      п╒я─п╦п╪п╟я■ п╡я┐пЇп╬п╩-п╡п╩п╟я│пҐп╦п╨п╟, я┴п╬п╠ п©я─п╬я┘я√пЄ я┌я√п╩ я┐п©я√пЇпҐп╟п╡ я│п╡я√п╧ пЇп╟п©п╦я│, п╟ я│п©я─п╟п╡пІпҐя√п╧
      пЄя┐п╠п╩я▄ я√п╪п╣пҐя√ - пҐя√. }
    StubNode: TAstNodeId;
    { п═п╣пЇя┐п╩я▄я┌п╟я┌-пЇп╟п©п╦я│ п©п╬п╡п╣я─я┌п╟я■я┌я▄я│я▐ я┤п╣я─п╣пЇ п©я─п╦я┘п╬п╡п╟пҐп╦п╧ п╡п╨п╟пЇя√п╡пҐп╦п╨ }
    ResultByRef: Boolean;
    ByReference: array[0..KISTOCHKA_MAX_PARAMETERS - 1] of Boolean;
    { п÷п╟я─п╟п╪п╣я┌я─ п╬пЁп╬п╩п╬я┬п╣пҐп╬ const: п©п╣я─п╣пЄп╟я┌п╦ пЄп╟п╩я√ п╪п╬пІпҐп╟, п©п╦я│п╟я┌п╦ - пҐя√. }
    ParamReadOnly: array[0..KISTOCHKA_MAX_PARAMETERS - 1] of Boolean;
    ParameterDesc: array[0..KISTOCHKA_MAX_PARAMETERS - 1] of LongInt;
    { п▓я√пЄп╨я─п╦я┌п╦п╧ п╪п╟я│п╦п╡ я┐ п©п╟я─п╟п╪п╣я┌я─я√: пҐп╬п╪п╣я─ п©я─п╦я┘п╬п╡п╟пҐп╬пЁп╬ я│п╩п╬я┌п╟ пЇ пЄп╬п╡пІп╦пҐп╬я▌, -1
      я▐п╨я┴п╬ п©п╟я─п╟п╪п╣я┌я─ пҐп╣ п╡я√пЄп╨я─п╦я┌п╦п╧ п╪п╟я│п╦п╡. }
    HiddenOf: array[0..KISTOCHKA_MAX_PARAMETERS - 1] of LongInt;
    { п║п╨я√п╩я▄п╨п╦ п©п╟я─п╟п╪п╣я┌я─я√п╡ п╬пЁп╬п╩п╬я┬п╣пҐп╬ п╡ пЇп╟пЁп╬п╩п╬п╡п╨я┐; ParameterCount п╠я√п╩я▄я┬п╦п╧ пҐп╟
      п╨я√п╩я▄п╨я√я│я┌я▄ п©я─п╦я┘п╬п╡п╟пҐп╦я┘ пЄп╬п╡пІп╦пҐ п╡я√пЄп╨я─п╦я┌п╦я┘ п╪п╟я│п╦п╡я√п╡. }
    NamedCount: LongInt;
    { п▓п╨п╩п╟пЄп╣пҐя√я│я┌я▄: 0 - п©я√пЄп©я─п╬пЁя─п╟п╪п╟ п╪п╬пЄя┐п╩я▐, 1 - п╡п╨п╩п╟пЄп╣пҐп╟ п╡ п©я√пЄп©я─п╬пЁя─п╟п╪я┐
      п╪п╬пЄя┐п╩я▐ я┌п╬я┴п╬. п▓п╨п╩п╟пЄп╣пҐп╟ п╠п╟я┤п╦я┌я▄ я─п╟п╪п╨я┐ п╠п╟я┌я▄п╨п╟ я┤п╣я─п╣пЇ я│я┌п╟я┌п╦я┤пҐя┐ п╩п╟пҐп╨я┐. }
    Level: LongInt;
    ParentRoutine: LongInt;
    { п║п╩п╬я┌ я─п╟п╪п╨п╦, пЄп╣ п╩п╣пІп╦я┌я▄ п╡п╨п╟пЇя√п╡пҐп╦п╨ пҐп╟ я─п╟п╪п╨я┐ п╠п╟я┌я▄п╨п╟ (0 - п╩п╟пҐп╨п╦ пҐп╣п╪п╟). }
    StaticLinkSlot: LongInt;
  end;

  { п⌡п╬п╨п╟п╩я▄пҐя√ пЇп╪я√пҐпҐя√ п╬п╠п╡я√пЄпҐп╬я≈ п©я√пЄп©я─п╬пЁя─п╟п╪п╦ пҐп╟ я┤п╟я│ п╨п╬п╪п©я√п╩я▐я├я√я≈ п╡п╨п╩п╟пЄп╣пҐп╬я≈:
    пЁп╩п╬п╠п╟п╩я▄пҐп╦п╧ Locals я┌п╬пЄя√ пҐп╟п╩п╣пІп╦я┌я▄ я┌я√п╧, я┴п╬ п╨п╬п╪п©я√п╩я▌я■я┌я▄я│я▐ пЇп╟я─п╟пЇ. }
  TStaticFrame = record
    Locals: array[0..KISTOCHKA_MAX_LOCALS - 1] of TSymbol;
    Count: LongInt;
    Routine: LongInt;
  end;

  TKind = (dkScalar, dkEnum, dkArray, dkRecord, dkPointer, dkSet);

  { п·п©п╦я│ я┌п╦п©я┐. п║п╨п╟п╩я▐я─пҐя√ я┌п╦п©п╦ п╪п╟я▌я┌я▄ я√пҐпЄп╣п╨я│ Ord(TTypeId). }
  TDesc = record
    Kind: TKind;
    Scalar: TTypeId;
    Size, Align: LongInt;
    Lo, Hi: Int64;
    Elem: LongInt;
    FirstField, FieldCount: LongInt;
    Target: LongInt;
    { п÷я─п╬я├п╣пЄя┐я─пҐп╦п╧ я┌п╦п©: я√пҐпЄп╣п╨я│ я│п╦пЁпҐп╟я┌я┐я─п╦ п╡ SigRoutines, я√пҐп╟п╨я┬п╣ -1. піп╣ п╡п╨п╟пЇя√п╡пҐп╦п╨
      (Target = -1) я√пЇ п©я√пЄп©п╦я│п╬п╪ пЄп╩я▐ пҐп╣п©я─я▐п╪п╬пЁп╬ п╡п╦п╨п╩п╦п╨я┐. }
    Sig: LongInt;
    { ShortString: 256 п╠п╟п╧я┌я√п╡, [0] - пЄп╬п╡пІп╦пҐп╟, [1..255] - п╠п╟п╧я┌п╦. п≈п╟
      я─п╬пЇп╨п╩п╟пЄп╨п╬я▌ я├п╣ п╪п╟я│п╦п╡ Char, п╟п╩п╣ пЄп╬п╡пІп╦пҐя┐ я┌я─п╣п╠п╟ пЇпҐп╟я┌п╦ п╬п╨я─п╣п╪п╬, я√пҐп╟п╨я┬п╣
      Length(S) я√ S := 'п╩я√я┌п╣я─п╟п╩' пҐп╣ п╪п╟п╩п╦ п╠ пЇп╡я√пЄп╨п╦ я≈я≈ п╡пЇя▐я┌п╦. }
    ShortStr: Boolean;
  end;

  TField = record
    NameOffset: PtrInt;
    NameLength, Offset, Desc: LongInt;
  end;

  TUserType = record
    NameOffset: PtrInt;
    NameLength, Desc: LongInt;
    { п°п╬пЄя┐п╩я▄, я┐ я▐п╨п╬п╪я┐ я┌п╦п© пҐп╟пЇп╡п╟пҐп╬. }
    Module: LongInt;
    { п╒п╦п© пҐп╟пЇп╡п╟пҐп╬ я─п╟пҐя√я┬п╣, пҐя√пІ п╬пЁп╬п╩п╬я┬п╣пҐп╬: `PRec = ^TRec` п©п╣я─п╣пЄ
      `TRec = record ...`. п°я√я│я├п╣ п╡ Descs я┐пІп╣ п╡п╦пЄя√п╩п╣пҐп╣, п╡п╪я√я│я┌
      пЄп╬п©п╦я┬п╣я┌я▄я│я▐, п╨п╬п╩п╦ п╬пЁп╬п╩п╬я┬п╣пҐпҐя▐ пЇ'я▐п╡п╦я┌я▄я│я▐. }
    IsForward: Boolean;
  end;

  TLoopVariable = record
    Place: TPlace;
    Displacement: LongInt;
  end;

var
  { п÷я┐п╩ я─я▐пЄп╨п╬п╡п╦я┘ п╩я√я┌п╣я─п╟п╩я√п╡: п╠п╟п╧я┌п╦ пЇ п╨я√пҐя├п╣п╡п╦п╪ пҐя┐п╩п╣п╪, пЄп╬п©п╦я│я┐я▌я┌я▄я│я▐ п©я√я│п╩я▐ п╨п╬пЄя┐;
    пЇп╡п╣я─пҐп╣пҐпҐя▐ - lea reg, [rip + п©я┐п╩] пЇ п╡п╦п©я─п╟п╡п╩п╣пҐпҐя▐п╪ я┐ п╨я√пҐя├я√. }
  PoolData: array[0..MaxPoolBytes - 1] of Byte;
  PoolLength: LongInt;
  { п├пҐя√я├я√п╟п╩я√пЇп╟я┌п╬я─п╦ пЁп╩п╬п╠п╟п╩я▄пҐп╦я┘ пЇп╪я√пҐпҐп╦я┘: я┬п╪п╟я┌п╨п╦ п╨п╬пЄя┐, я┴п╬ п╡п╦п╨п╩п╦п╨п╟я▌я┌я▄я│я▐ пҐп╟ я│я┌п╟я─я┌я√. }
  InitThunk: array[0..MaxInitThunks - 1] of LongInt;
  InitCount: LongInt;
  { п▓п╦п╨п╩п╦п╨п╦ п©я√пЄп©я─п╬пЁя─п╟п╪, я┴п╬ я┴п╣ пҐп╣ п╪п╟я▌я┌я▄ я┌я√п╩п╟ (forward). }
  CallFixPosition, CallFixRoutine: array[0..MaxCallFixups - 1] of LongInt;
  CallFixCount: LongInt;
  PoolFixPosition, PoolFixOffset: array[0..MaxPoolFixups - 1] of LongInt;
  PoolFixCount: LongInt;
  HeaderSize: LongInt = LinuxHeaderSize;
  Target: TCodeTarget = ctLinux;
  { п÷я√пЄп©я─п╬пЁя─п╟п╪п╟ - я┤п╦я│я┌п╦п╧ п╟я│п╣п╪п╠п╩п╣я─ (assembler; nostackframe). }
  AsmRoutine: Boolean;
  Text: PChar;
  TextLength: LongInt;
  Tree: PAstArena;
  { п°п╬пЄя┐п╩я▄, я▐п╨п╦п╧ пЇп╟я─п╟пЇ пЇп╠п╦я─п╟я■я┌я▄я│я▐: п╧п╬пЁп╬ п╡п╩п╟я│пҐя√ я√п╪п╣пҐп╟ п╡п╦пЄпҐп╬ п©п╣я─я┬п╦п╪п╦. }
  CompilingModule: LongInt;
  Buffer: ^TImage;
  Size: LongInt;
  { п≈я│я┐п╡ я┐ п╠я┐я└п╣я─я√, пЄп╣ я│я┌п╬я≈я┌я▄ 8-п╠п╟п╧я┌п╬п╡п╟ п╟пЄя─п╣я│п╟ п╨я√пҐя├я▐ .bss (mov r15, imm64).
    п░пЄя─п╣я│п╟ п╡я√пЄп╬п╪п╟ п╩п╦я┬п╣ п©я√я│п╩я▐ пЇп╟пЁп╬п╩п╬п╡п╨п╟, я┌п╬пІ п©п╬п╩п╣ пЄп╬п©п╦я│я┐я■я┌я▄я│я▐ п╡ п╨я√пҐя├я√.
    -1 - п©п╬п╩я√п╡ пҐп╣п╪п╟я■ (я├я√п╩я▄ UEFI п╟п╠п╬ пЁп╩п╬п╠п╟п╩я▄пҐп╦я┘ пЇп╪я√пҐпҐп╦я┘ пҐп╣ п╠я┐п╩п╬). }
  GlobalBaseFix: LongInt;
  Failure: TCodeError;
  FailureOffset: LongInt;
  { п·я│я┌п╟пҐпҐя√п╧ пЇп╟п©п╦я│ я┐ п©п╟п╪'я▐я┌я▄: пЄп╣ п╡я√пҐ я│п╨я√пҐя┤п╦п╡я│я▐ п╡ п╠я┐я└п╣я─я√ я√ я┴п╬ я│п╟п╪п╣ пЇп╟п©п╦я│п╟пҐп╬.
    п╞п╨я┴п╬ п╪я√пІ пҐп╦п╪ я√ п©п╬я┌п╬я┤пҐп╦п╪ п╪я√я│я├п╣п╪ пҐя√я┤п╬пЁп╬ пҐп╣ п╣п╪я√я┌п╬п╡п╟пҐп╬ п╧ пҐп╣ п©п╬я│я┌п╟п╡п╩п╣пҐп╬
    п╪я√я┌п╨п╦ п©п╣я─п╣я┘п╬пЄя┐, я┌п╬ я┤п╦я┌п╟пҐпҐя▐ я┌п╬пЁп╬ я│п╟п╪п╬пЁп╬ я│п╩п╬я┌п╟ пЇп╟п╧п╡п╣: пЇпҐп╟я┤п╣пҐпҐя▐ п╡пІп╣ п╡ rax. }
  LastStoreEnd: LongInt;
  LastStorePlace: TPlace;
  LastStoreDisp: LongInt;
  LastStoreType: TTypeId;
  Globals: array[0..KISTOCHKA_MAX_VARIABLES - 1] of TSymbol;
  GlobalCount: LongInt;
  GlobalSlots: LongInt;
  ArgvSlot: LongInt;
  { п·я│я┌п╟пҐпҐя√п╧ п╣п╩п╣п╪п╣пҐя┌ - я┌п╦п╪я┤п╟я│п╬п╡п╦п╧ п╬п©п╦я│ пЄп╩я▐ п╡п╦п╨п╩п╦п╨я┐ я┤п╣я─п╣пЇ пЇп╪я√пҐпҐя┐. }
  Routines: array[0..KISTOCHKA_MAX_TOTAL_ROUTINES - 1] of TRoutine;
  SigRoutines: array[0..MaxSigs - 1] of TRoutine;
  SigCount: LongInt;
  { п▓п╦п╨п╩п╦п╨ я┤п╣я─п╣пЇ пЇп╪я√пҐпҐя┐: Invoke п╠п╣я─п╣ п╟пЄя─п╣я│я┐ пЇ я├я▄п╬пЁп╬ я│п╦п╪п╡п╬п╩я┐ пЇп╟п╪я√я│я┌я▄ call rel32. }
  ViaActive: Boolean;
  ViaSymbol: TSymbol;
  RoutineCount: LongInt;
  { RoutineCount пҐп╟ п╡я┘п╬пЄя√ п╡ п©п╬я┌п╬я┤пҐп╦п╧ п╪п╬пЄя┐п╩я▄: п╪п╣пІп╟ я▌пҐя√я┌п╟ я─п╟я┘я┐я■я┌я▄я│я▐ п╡я√пЄ пҐя▄п╬пЁп╬. }
  ModuleRoutineStart: LongInt;
  Locals: array[0..KISTOCHKA_MAX_LOCALS - 1] of TSymbol;
  LocalCount: LongInt;
  { п°п╬пЄя┐п╩я√, п╡п╦пЄп╦п╪я√ пЇ п©п╬я┌п╬я┤пҐп╬пЁп╬: я│п╟п╪ я√ п╡я│я√, я┴п╬ п╡пІп╣ я│п╨п╬п╪п©я√п╩я▄п╬п╡п╟пҐя√ (uses
    я√пЄп╣ п©п╣я─я┬п╦п╪). п÷п╬я┌я─я√п╠пҐя√, я┴п╬п╠ я┐п©я√пЇпҐп╟я┌п╦ `п°п╬пЄя┐п╩я▄.п├п╪'я▐`. }
  ModulesNow: PModuleList;
  ModulesVisible: LongInt;
  { п║я┌п╣п╨ п╩п╣п╨я│п╦я┤пҐп╦я┘ п╬п╠п╩п╟я│я┌п╣п╧: StaticFrames[I] - п╩п╬п╨п╟п╩я▄пҐя√ п©я√пЄп©я─п╬пЁя─п╟п╪п╦ я─я√п╡пҐя▐ I. }
  StaticFrames: array[0..KISTOCHKA_MAX_STATIC_DEPTH - 1] of TStaticFrame;
  { п═я√п╡п╣пҐя▄ п©я√пЄп©я─п╬пЁя─п╟п╪п╦, я▐п╨я┐ п╨п╬п╪п©я√п╩я▌я■п╪п╬ пЇп╟я─п╟пЇ. }
  NestingLevel: LongInt;
  { -1 - пЁп╬п╩п╬п╡пҐп╟ п©я─п╬пЁя─п╟п╪п╟. }
  Current: LongInt;
  { п║п╨я√п╩я▄п╨п╦ try-я┌я√п╩ пЇп╟я─п╟пЇ пЁп╣пҐп╣я─я┐я■я┌я▄я│я▐. `exit` я┐я│п╣я─п╣пЄп╦пҐя√ пҐп╦я┘ п╡п╦п╧я┬п╬п╡ п╠п╦ пЇ
    п©я√пЄп©я─п╬пЁя─п╟п╪п╦, пҐп╣ п╡п╦п╨п╬пҐп╟п╡я┬п╦ п╠п╩п╬п╨ "пҐп╟я─п╣я┬я┌я√", я┌п╬п╪я┐ я┌п╟п╪ п╡я√пҐ - п╡я√пЄп╪п╬п╡п╟. }
  TryDepth: LongInt;
  ResultSlot: LongInt;
  { п▓п╦п╨п╩п╦п╨п╟я┤ я┐пІп╣ п©п╬п╨п╩п╟п╡ п╟пЄя─п╣я│я┐ п©я─п╦пЇпҐп╟я┤п╣пҐпҐя▐ пЄп╩я▐ я─п╣пЇя┐п╩я▄я┌п╟я┌я┐-пЇп╟п©п╦я│я┐ }
  ResultDestPending: Boolean;
  ProgramName: TAstNodeId;
  Loops: array[0..MaxLoops - 1] of TLoopVariable;
  LoopCount: LongInt;
  { п▓п╨п╩п╟пЄп╣пҐя√я│я┌я▄ я├п╦п╨п╩я√п╡ пЄп╩я▐ break/continue: пҐп╟ п╨п╬пІп╣пҐ я├п╦п╨п╩ - п╟пЄя─п╣я│п╟
    п©п╬я┤п╟я┌п╨я┐ пҐп╟я│я┌я┐п©пҐп╬я≈ я√я┌п╣я─п╟я├я√я≈ я┌п╟ п╪п╣пІп╟ я┐ я│п©п╦я│п╨я┐ я│я┌я─п╦п╠п╨я√п╡ п╡п╦я┘п╬пЄя┐. }
  LoopNest: LongInt;
  ContinueTarget: array[0..MaxLoops - 1] of LongInt;
  BreakStart: array[0..MaxLoops - 1] of LongInt;
  BreakJumps: array[0..MaxBreakJumps - 1] of LongInt;
  BreakCount: LongInt;
  { continue я┐ for я│я┌я─п╦п╠п╟я■ п╡п©п╣я─п╣пЄ, пЄп╬ п╨я─п╬п╨я┐ п╩я√я┤п╦п╩я▄пҐп╦п╨п╟, я▐п╨п╦п╧ я┴п╣ пҐп╣
    пЇпЁп╣пҐп╣я─п╬п╡п╟пҐп╦п╧, я┌п╬пІ п╧п╬пЁп╬ я│я┌я─п╦п╠п╨п╦ я┌п╣пІ п©п╟я┌я┤п╟я┌я▄я│я▐ п©я√пЇпҐя√я┬п╣. }
  ContinueJumps: array[0..MaxBreakJumps - 1] of LongInt;
  ContinueCount: LongInt;
  ContinueStart: array[0..MaxLoops - 1] of LongInt;
  Descs: array[0..MaxDescs - 1] of TDesc;
  { п■п╣я│п╨я─п╦п©я┌п╬я─ п╬п©п╦я│я┐я■ п©п╟я─п╟п╪п╣я┌я─ `array of T`: п╡п╨п╟пЇя√п╡пҐп╦п╨ пҐп╟ п╣п╩п╣п╪п╣пҐя┌ п©п╩я▌я│
    п©я─п╦я┘п╬п╡п╟пҐп╟ пЄп╬п╡пІп╦пҐп╟ п╡ я│я┐я│я√пЄпҐя▄п╬п╪я┐ я│п╩п╬я┌я√ я─п╟п╪п╨п╦. }
  IsOpenArrayDesc: array[0..MaxDescs - 1] of Boolean;
  DescCount: LongInt;
  Fields: array[0..MaxFields - 1] of TField;
  FieldCount: LongInt;
  UserTypes: array[0..MaxUserTypes - 1] of TUserType;
  UserTypeCount: LongInt;

procedure Fail(Code: TCodeError; Node: TAstNodeId);
begin
  if Failure <> ceNone then
    Exit;
  Failure := Code;
  if Node >= 0 then
    FailureOffset := Tree^.Nodes[Node].StartOffset
  else
    FailureOffset := 0;
end;

{ ---------- п╠п╟п╧я┌п╦ ---------- }

procedure Emit(Value: Byte);
begin
  if Size >= KISTOCHKA_MAX_IMAGE then
  begin
    Fail(ceTooLarge, -1);
    Exit;
  end;
  Buffer^[Size] := Value;
  Inc(Size);
end;

procedure Emit2(A, B: Byte);
begin
  Emit(A);
  Emit(B);
end;

procedure Emit3(A, B, C: Byte);
begin
  Emit(A);
  Emit(B);
  Emit(C);
end;

procedure Emit4(A, B, C, D: Byte);
begin
  Emit(A);
  Emit(B);
  Emit(C);
  Emit(D);
end;

procedure EmitNumber(Value: QWord; Bytes: LongInt);
var
  I: LongInt;
begin
  for I := 0 to Bytes - 1 do
    Emit(Byte((Value shr (8 * I)) and $FF));
end;

{ п°п╣пІп╟ п╡я│я√я┘ пЁп╩п╬п╠п╟п╩я▄пҐп╦я┘ пЇп╪я√пҐпҐп╦я┘ пЇп╟п╩п╣пІп╦я┌я▄ п╡я√пЄ я├я√п╩я√: я┐ Linux п╡п╬пҐп╦ п╩п╣пІп╟я┌я▄ я┐
  .bss п╬п╠я─п╟пЇя┐, п╡ UEFI - пҐп╟ я│я┌п╣п╨я┐ п©я─п╬я┬п╦п╡п╨п╦, пЄп╣ я│я┌п╣п╩я▐ - MaxFrame. }
function GlobalLimit: LongInt;
begin
  if Target = ctUefi then
    GlobalLimit := MaxFrame
  else
    GlobalLimit := MaxGlobals;
end;

procedure Patch(Position: LongInt; Value: LongInt);
var
  I: LongInt;
  Bits: LongWord;
begin
  if Failure <> ceNone then
    Exit;
  Bits := LongWord(Value);
  for I := 0 to 3 do
    Buffer^[Position + I] := Byte((Bits shr (8 * I)) and $FF);
end;

{ п╒п╣ я│п╟п╪п╣ пЄп╩я▐ 64-п╠я√я┌п╬п╡п╬я≈ п╟пЄя─п╣я│п╦: mov r15, imm64 пҐп╣я│п╣ п©п╬п╡пҐя┐ п╟пЄя─п╣я│я┐ .bss. }
procedure Patch64(Position: LongInt; Value: QWord);
var
  I: LongInt;
begin
  if Failure <> ceNone then
    Exit;
  for I := 0 to 7 do
    Buffer^[Position + I] := Byte((Value shr (8 * I)) and $FF);
end;

{ rel32 пЄп╬ п©я√пЄп©я─п╬пЁя─п╟п╪п╦: п╡я√пЄп╬п╪п╟ - п╬пЄя─п╟пЇя┐, forward - пЇ п╡п╦п©я─п╟п╡п╩п╣пҐпҐя▐п╪ пЇпЁп╬пЄп╬п╪. }
procedure EmitCallTarget(Routine: LongInt);
begin
  if Routines[Routine].Position >= 0 then
    EmitNumber(LongWord(Routines[Routine].Position - (Size + 4)), 4)
  else if CallFixCount >= MaxCallFixups then
  begin
    if Failure = ceNone then
      Failure := ceTooLarge;
    EmitNumber(0, 4);
  end
  else
  begin
    CallFixPosition[CallFixCount] := Size;
    CallFixRoutine[CallFixCount] := Routine;
    Inc(CallFixCount);
    EmitNumber(0, 4);
  end;
end;

{ п÷п╣я─п╣я┘я√пЄ я┐п©п╣я─п╣пЄ; п©п╬п╡п╣я─я┌п╟я■ п╪я√я│я├п╣, п╨я┐пЄп╦ п©п╬я┌я√п╪ пЇп╟п©п╦я│п╟я┌п╦ п╡я√пЄя│я┌п╟пҐя▄. }
function Jump(Opcode1, Opcode2: Byte): LongInt;
begin
  Emit(Opcode1);
  if Opcode2 <> 0 then
    Emit(Opcode2);
  Result := Size;
  EmitNumber(0, 4);
end;

function JumpIfFalse: LongInt;
begin
  Emit3($48, $85, $C0);        { test rax, rax }
  Result := Jump($0F, $84);    { jz }
end;

function JumpIfTrue: LongInt;
begin
  Emit3($48, $85, $C0);
  Result := Jump($0F, $85);    { jnz }
end;

procedure Land(Position: LongInt);
begin
  Patch(Position, Size - (Position + 4));
  { п║я▌пЄп╦ п╪п╬пІп╣ п©я─п╦п╧я┌п╦ п©п╣я─п╣я┘я√пЄ, п╪п╦пҐп╟я▌я┤п╦ п©п╬п©п╣я─п╣пЄпҐя√п╧ пЇп╟п©п╦я│ я┐ п©п╟п╪'я▐я┌я▄: п╡я√п╨пҐп╬
    "пЇп╟п©п╦я│ -> я┤п╦я┌п╟пҐпҐя▐" п╠я√п╩я▄я┬п╣ пҐп╣ пЄя√я■. }
  LastStoreEnd := -1;
end;

procedure JumpBack(Opcode1, Opcode2: Byte; Target: LongInt);
begin
  Emit(Opcode1);
  if Opcode2 <> 0 then
    Emit(Opcode2);
  EmitNumber(LongWord(Target - (Size + 4)), 4);
end;

procedure EmitExit;
begin
  if Target = ctUefi then
  begin
    { п║я┌п╟я┌я┐я│ я┐ rax; п╡я√пЄпҐп╬п╡п╩я▌я■п╪п╬ я─п╣пЁя√я│я┌я─п╦, пЇп╠п╣я─п╣пІп╣пҐя√ п╡я┘п╬пЄп╬п╪, я√ п╡п╣я─я┌п╟я■п╪п╬я│я▐ я┐
      п©я─п╬я┬п╦п╡п╨я┐. }
    Emit3($4C, $89, $FC);        { mov rsp, r15 }
    Emit2($41, $5F);             { pop r15 }
    Emit2($5E, $5F);             { pop rsi; pop rdi }
    Emit($C3);                   { ret }
    Exit;
  end;
  Emit3($48, $89, $C7);          { mov rdi, rax }
  Emit($B8);                     { mov eax, 231 (exit_group) }
  EmitNumber(231, 4);
  Emit2($0F, $05);               { syscall }
end;

procedure LoadImmediate(Register: Byte; Value: Int64);
begin
  { п²п╟п╧п╨п╬я─п╬я┌я┬п╣ п©п╬пЄп╟пҐпҐя▐ я│я┌п╟п╩п╬я≈. п÷п╬п╡пҐп╦п╧ mov r64, imm64 - 10 п╠п╟п╧я┌я√п╡,
    п╟ пЄп╩я▐ п╪п╟п╩п╦я┘ я┤п╦я│п╣п╩ пЄп╬я│п╦я┌я▄ 5 п╟п╠п╬ 7. піп╣ я┌я─п╣я┌п╦пҐп╟ п╨п╬пЄя┐ п╡ п©я─п╬я│я┌п╦я┘
    п╬п©п╣я─п╟я┌п╬я─п╟я┘ (R := R + 1). }
  if (Register < 8) and (Value >= 0) and (Value <= $FFFFFFFF) then
  begin
    Emit($B8 + Register);                { mov r32, imm32 - 5 п╠п╟п╧я┌я√п╡ }
    EmitNumber(QWord(Value), 4);
  end
  else if (Register < 8) and (Value >= -2147483648) and (Value < 0) then
  begin
    Emit3($48, $C7, $C0 + Register);     { mov r64, imm32 - 7 п╠п╟п╧я┌я√п╡ }
    EmitNumber(QWord(Value), 4);
  end
  else
  begin
    Emit2($48, $B8 + Register);          { mov r64, imm64 }
    EmitNumber(QWord(Value), 8);
  end;
end;

{ ---------- я√п╪п╣пҐп╟ п╧ я┌п╦п©п╦ ---------- }

function LowerChar(C: Char): Char;
begin
  if (C >= 'A') and (C <= 'Z') then
    LowerChar := Chr(Ord(C) + 32)
  else
    LowerChar := C;
end;

{ п÷п╣я─я┬п╣ я√п╪'я▐ - пЇп╟ п╟пЄя─п╣я│п╬я▌ п╡ я┌п╣п╨я│я┌я√ п╠я┐пЄя▄-я▐п╨п╬пЁп╬ п╪п╬пЄя┐п╩я▐, пЄя─я┐пЁп╣ - пЇя│я┐п╡ я┐ я┌п╣п╨я│я┌я√
  п©п╬я┌п╬я┤пҐп╬пЁп╬. }
function SameName(FirstAddress: PtrInt; FirstLength, SecondOffset,
  SecondLength: LongInt): Boolean;
var
  I: LongInt;
  First: PChar;
begin
  SameName := False;
  if FirstLength <> SecondLength then
    Exit;
  First := PChar(FirstAddress);
  for I := 0 to FirstLength - 1 do
    if LowerChar(First[I]) <> LowerChar(Text[SecondOffset + I]) then
      Exit;
  SameName := True;
end;

function NodeLength(Node: TAstNodeId): LongInt;
begin
  NodeLength := Tree^.Nodes[Node].EndOffset - Tree^.Nodes[Node].StartOffset;
end;

function WordIs(Offset, Length: LongInt; Spelling: PChar): Boolean;
var
  I: LongInt;
begin
  WordIs := False;
  for I := 0 to Length - 1 do
    if (Spelling[I] = #0) or (LowerChar(Text[Offset + I]) <> Spelling[I]) then
      Exit;
  WordIs := Spelling[Length] = #0;
end;

{ п÷п╣я─я┬п╟ п╩п╣п╨я│п╣п╪п╟ п©я√я│п╩я▐ п╡я┐пЇп╩п╟. п■п╣я─п╣п╡п╬ пҐп╣ пЇп╠п╣я─я√пЁп╟я■ я│п╣п╩п╣п╨я┌п╬я─п╦ п╩я√п╡п╬я≈ я┤п╟я│я┌п╦пҐп╦,
  я┌п╬п╪я┐ п©п╣я─п╣п╡я√я─я▐я■п╪п╬ я┌п╣п╨я│я┌: я√пҐп╟п╨я┬п╣ A[1] := 2 я┌п╦я┘п╬ я│я┌п╟п╩п╬ п╠ A := 2. }
function TokenAfter(Node: TAstNodeId): TTokenKind;
var
  Lexer: TLexer;
  Token: TToken;
  Start: LongInt;
begin
  Start := Tree^.Nodes[Node].EndOffset;
  LexerInit(Lexer, Text + Start, TextLength - Start);
  Token := LexerNext(Lexer);
  TokenAfter := Token.Kind;
end;


{ п■я┐пІп╨п╦ я─п╬пЇя┬п╦я─я▌я▌я┌я▄ п╪п╣пІя√ п╡я┐пЇп╩п╟: пЄп╩я▐ (B) я√п╪'я▐ - п╩п╦я┬п╣ B. }
procedure NameSpan(Node: TAstNodeId; out Offset, Length: LongInt);
var
  Lexer: TLexer;
  Token: TToken;
  Start, I: LongInt;
  C: Char;
begin
  Start := Tree^.Nodes[Node].StartOffset;
  { п╗п╡п╦пЄп╨п╦п╧ я┬п╩я▐я┘: п╡я┐пЇп╬п╩ пЇп╟пЇп╡п╦я┤п╟п╧ п©п╬я┤п╦пҐп╟я■я┌я▄я│я▐ п©я─п╬я│я┌п╬ пЇ я√п╪п╣пҐя√, п╠п╣пЇ пЄя┐пІп╬п╨.
    п╒п╬пЄя√ п©п╬п╡пҐп╦п╧ п╩п╣п╨я│п╣я─ пҐп╣ п©п╬я┌я─я√п╠п╣пҐ - п╪п╣пІп╟ я√п╪п╣пҐя√ я■ п©я─п╬п╠я√пЁп╬п╪ п╩я√я┌п╣я─ я√п╪п╣пҐя√ п╡я√пЄ
    Start, я√ я│п╟п╪п╣ я┌п╟п╨п╦п╧ span п©п╬п╡п╣я─пҐя┐п╡ п╠п╦ LexerNext: SkipTrivia пҐп╟ п╩я√я┌п╣я─я√
    я√п╪п╣пҐя√ пҐя√я┤п╬пЁп╬ пҐп╣ пЇ'я≈пЄп╟я■, п╟ ReadIdentifier я┤п╦я┌п╟я■ я┌п╬п╧ я│п╟п╪п╦п╧ п©я─п╬п╠я√пЁ. п■я┐пІп╨п╦,
    п©я─п╬п╠я√п╩п╦ п╧ п╨п╬п╪п╣пҐя┌п╟я─я√ п╩п╦я┬п╟я▌я┌я▄я│я▐ пҐп╟ п©п╬п╡я√п╩я▄пҐп╬п╪я┐ я┬п╩я▐я┘я┐ пҐп╦пІя┤п╣. }
  if (Text <> nil) and (Start >= 0) and (Start < TextLength) then
  begin
    C := Text[Start];
    if ((C >= 'a') and (C <= 'z')) or ((C >= 'A') and (C <= 'Z')) or
       (C = '_') then
    begin
      I := Start + 1;
      while (I < TextLength) and
            (((Text[I] >= 'a') and (Text[I] <= 'z')) or
             ((Text[I] >= 'A') and (Text[I] <= 'Z')) or
             ((Text[I] >= '0') and (Text[I] <= '9')) or
             (Text[I] = '_')) do
        I := I + 1;
      Offset := Start;
      Length := I - Start;
      Exit;
    end;
  end;
  LexerInit(Lexer, Text + Start, TextLength - Start);
  repeat
    Token := LexerNext(Lexer);
  until Token.Kind <> tkLParen;
  Offset := Start + Token.Offset;
  Length := Token.Length;
end;

procedure NameAddress(Node: TAstNodeId; out Address: PtrInt;
  out Length: LongInt);
var
  Offset: LongInt;
begin
  NameSpan(Node, Offset, Length);
  Address := PtrInt(Text) + Offset;
end;

function NameIs(Node: TAstNodeId; Spelling: PChar): Boolean;
var
  Offset, Length: LongInt;
begin
  NameSpan(Node, Offset, Length);
  NameIs := WordIs(Offset, Length, Spelling);
end;

function TypeByName(Offset, Length: LongInt): TTypeId;
begin
  Result := ttNone;
  if WordIs(Offset, Length, 'byte') then Result := ttByte
  else if WordIs(Offset, Length, 'word') then Result := ttWord
  else if WordIs(Offset, Length, 'longword') then Result := ttLongWord
  else if WordIs(Offset, Length, 'cardinal') then Result := ttLongWord
  else if WordIs(Offset, Length, 'qword') then Result := ttQWord
  else if WordIs(Offset, Length, 'shortint') then Result := ttShortInt
  else if WordIs(Offset, Length, 'smallint') then Result := ttSmallInt
  else if WordIs(Offset, Length, 'longint') then Result := ttLongInt
  else if WordIs(Offset, Length, 'integer') then Result := ttLongInt
  else if WordIs(Offset, Length, 'int64') then Result := ttInt64
  else if WordIs(Offset, Length, 'boolean') then Result := ttBoolean
  else if WordIs(Offset, Length, 'char') then Result := ttChar
  else if WordIs(Offset, Length, 'ansichar') then Result := ttChar
  else if WordIs(Offset, Length, 'dword') then Result := ttLongWord
  else if WordIs(Offset, Length, 'sizeint') then Result := ttInt64
  else if WordIs(Offset, Length, 'ptrint') then Result := ttInt64
  else if WordIs(Offset, Length, 'ptruint') then Result := ttQWord;
end;

{ п╒п╦п© пЇ п╡я┐пЇп╩п╟ akNamedType; ttNone, я▐п╨я┴п╬ я├п╣ пҐп╣ п©я─п╬я│я┌п╦п╧ п╡п╠я┐пЄп╬п╡п╟пҐп╦п╧ я┌п╦п©. }
function TypeOfNode(Node: TAstNodeId): TTypeId;
var
  Offset, Length: LongInt;
begin
  TypeOfNode := ttNone;
  if (Node < 0) or (Tree^.Nodes[Node].Kind <> akNamedType) then
    Exit;
  Offset := Tree^.Nodes[Node].StartOffset;
  Length := NodeLength(Node);
  { п°п╣пІя√ п╡я┐пЇп╩п╟ п╪п╬пІя┐я┌я▄ п╪я√я│я┌п╦я┌п╦ п©я─п╬п╠я√п╩ п©я√я│п╩я▐ я√п╪п╣пҐя√. }
  while (Length > 0) and (Text[Offset + Length - 1] <= ' ') do
    Dec(Length);
  TypeOfNode := TypeByName(Offset, Length);
end;

function TypeBits(T: TTypeId): LongInt;
begin
  case T of
    ttByte, ttShortInt, ttBoolean, ttChar: TypeBits := 8;
    ttWord, ttSmallInt: TypeBits := 16;
    ttLongWord, ttLongInt: TypeBits := 32;
  else
    TypeBits := 64;
  end;
end;

function TypeClass(T: TTypeId): TClass;
begin
  case T of
    ttQWord: TypeClass := ecU;
    ttBoolean: TypeClass := ecB;
    ttChar: TypeClass := ecC;
  else
    TypeClass := ecS;
  end;
end;

function TypeNarrow(T: TTypeId): Boolean;
begin
  TypeNarrow := T in [ttByte, ttWord, ttLongWord, ttShortInt, ttSmallInt];
end;

function IsInteger(T: TTypeId): Boolean;
begin
  IsInteger := not (T in [ttNone, ttBoolean, ttChar]);
end;

function TypeMin(T: TTypeId): Int64;
begin
  case T of
    ttShortInt: TypeMin := -128;
    ttSmallInt: TypeMin := -32768;
    ttLongInt: TypeMin := -2147483648;
    ttInt64: TypeMin := -9223372036854775807 - 1;
  else
    TypeMin := 0;
  end;
end;

function TypeMax(T: TTypeId): Int64;
begin
  case T of
    ttByte, ttChar: TypeMax := 255;
    ttBoolean: TypeMax := 1;
    ttWord: TypeMax := 65535;
    ttLongWord: TypeMax := 4294967295;
    ttShortInt: TypeMax := 127;
    ttSmallInt: TypeMax := 32767;
    ttLongInt: TypeMax := 2147483647;
  else
    TypeMax := 9223372036854775807;
  end;
end;

function ExprOfType(T: TTypeId): TExpr;
begin
  Result.Cls := TypeClass(T);
  Result.Bits := TypeBits(T);
  Result.Narrow := TypeNarrow(T);
  Result.IsConst := False;
  Result.Value := 0;
  Result.TypeId := T;
  Result.Desc := -1;
end;

function ConstExprOf(Cls: TClass; Value: Int64): TExpr;
begin
  Result.Cls := Cls;
  Result.Bits := 0;
  Result.Narrow := False;
  Result.IsConst := True;
  Result.Value := Value;
  Result.TypeId := ttNone;
  Result.Desc := -1;
end;

function TypeSize(T: TTypeId): LongInt;
begin
  TypeSize := TypeBits(T) div 8;
end;

procedure InitDescs;
var
  T: TTypeId;
begin
  DescCount := Ord(High(TTypeId)) + 1;
  for T := Low(TTypeId) to High(TTypeId) do
  begin
    Descs[Ord(T)].Kind := dkScalar;
    Descs[Ord(T)].Scalar := T;
    Descs[Ord(T)].Size := TypeSize(T);
    Descs[Ord(T)].Align := TypeSize(T);
    Descs[Ord(T)].Lo := 0;
    Descs[Ord(T)].Hi := 0;
    Descs[Ord(T)].Elem := -1;
    Descs[Ord(T)].FirstField := 0;
    Descs[Ord(T)].FieldCount := 0;
    Descs[Ord(T)].Target := -1;
    Descs[Ord(T)].ShortStr := False;
  end;
end;

function NewDesc(Kind: TKind; Node: TAstNodeId): LongInt;
begin
  if DescCount >= MaxDescs then
  begin
    Fail(ceTooLarge, Node);
    Exit(-1);
  end;
  NewDesc := DescCount;
  Inc(DescCount);
  Descs[NewDesc] := Descs[0];
  Descs[NewDesc].Kind := Kind;
  Descs[NewDesc].Scalar := ttNone;
  Descs[NewDesc].Elem := -1;
  Descs[NewDesc].Target := -1;
  Descs[NewDesc].Sig := -1;
  Descs[NewDesc].ShortStr := False;
end;

function ScalarOf(D: LongInt): TTypeId;
begin
  if (D >= 0) and (Descs[D].Kind in [dkScalar, dkEnum, dkSet]) then
    ScalarOf := Descs[D].Scalar
  else
    ScalarOf := ttNone;
end;

function IsPointerDesc(D: LongInt): Boolean;
begin
  IsPointerDesc := (D >= 0) and (Descs[D].Kind = dkPointer);
end;

function IsEnumerationDesc(D: LongInt): Boolean;
begin
  IsEnumerationDesc := (D >= 0) and (Descs[D].Kind = dkEnum);
end;

{ п°пҐп╬пІп╦пҐп╟ - п╬п╨я─п╣п╪п╦п╧ п╡п╦пЄ я┌п╦п©я┐, я┘п╬я┤ я√ пЇп╠п╣я─я√пЁп╟я■я┌я▄я│я▐ я▐п╨ LongWord. п▒п╣пЇ я├я√я■я≈
  п╬пЇпҐп╟п╨п╦ `S := LongWord` я√ `LongWord := S` п╨п╬п╪п©я√п╩я▌п╡п╟п╩п╦я│я▐ п╠, п╟ + - * пҐп╟пЄ
  п╪пҐп╬пІп╦пҐп╟п╪п╦ п©я√я┬п╩п╦ п╠ я┐ я├я√п╩я┐ п╟я─п╦я└п╪п╣я┌п╦п╨я┐. }
function IsSetDesc(D: LongInt): Boolean;
begin
  IsSetDesc := (D >= 0) and (Descs[D].Kind = dkSet);
end;

{ п·п©п╦я│ п╪пҐп╬пІп╦пҐп╦: п╪п╟я│п╨п╟ пҐп╟ 32 п╣п╩п╣п╪п╣пҐя┌п╦. п·пЄп╦пҐ п╬п©п╦я│ пҐп╟ п╠п╟пЇп╬п╡п╦п╧ я┌п╦п©, я┴п╬п╠
  `S := T` я√ `S = T` п╠п╟я┤п╦п╩п╦ я┌п╬п╧ я│п╟п╪п╦п╧ я┌п╦п©, п╟ пҐп╣ пЄп╡п╟ п╬пЄпҐп╟п╨п╬п╡я√. }
function SetDesc(Target: LongInt; Node: TAstNodeId): LongInt;
var
  I: LongInt;
begin
  for I := DescCount - 1 downto Ord(High(TTypeId)) + 1 do
    if (Descs[I].Kind = dkSet) and (Descs[I].Target = Target) then
      Exit(I);
  SetDesc := NewDesc(dkSet, Node);
  if SetDesc < 0 then
    Exit;
  Descs[SetDesc].Scalar := ttLongWord;
  Descs[SetDesc].Size := 4;
  Descs[SetDesc].Align := 4;
  Descs[SetDesc].Target := Target;
end;

function PointerTo(Target: LongInt; Node: TAstNodeId): LongInt;
var
  I: LongInt;
begin
  for I := 0 to DescCount - 1 do
    if (Descs[I].Kind = dkPointer) and (Descs[I].Target = Target) and
       (Descs[I].Sig < 0) then
      Exit(I);
  PointerTo := NewDesc(dkPointer, Node);
  if PointerTo >= 0 then
  begin
    Descs[PointerTo].Target := Target;
    Descs[PointerTo].Size := 8;
    Descs[PointerTo].Align := 8;
  end;
end;

{ ShortString - я┌п╟ я│п╟п╪п╟ я─п╬пЇп╨п╩п╟пЄп╨п╟, я┴п╬ п╡ FPC: 256 п╠п╟п╧я┌я√п╡, п╠п╟п╧я┌ [0] -
  пЄп╬п╡пІп╦пҐп╟, пЄп╟п╩я√ п╠п╟п╧я┌п╦. п·пЄп╦пҐ п╬п©п╦я│ пҐп╟ п╡п╣я│я▄ п╬п╠я─п╟пЇ, я┴п╬п╠ `S := T` я√ п©я─п╦я│п╡п╬я■пҐпҐя▐
  п╩я√я┌п╣я─п╟п╩п╟ п╠п╟я┤п╦п╩п╦ я┌п╬п╧ я│п╟п╪п╦п╧ я┌п╦п©. }
function ShortStringDesc(Node: TAstNodeId): LongInt;
var
  I: LongInt;
begin
  for I := 0 to DescCount - 1 do
    if (Descs[I].Kind = dkArray) and Descs[I].ShortStr then
      Exit(I);
  ShortStringDesc := NewDesc(dkArray, Node);
  if ShortStringDesc < 0 then
    Exit;
  Descs[ShortStringDesc].Elem := Ord(ttChar);
  Descs[ShortStringDesc].Lo := 0;
  Descs[ShortStringDesc].Hi := 255;
  Descs[ShortStringDesc].Size := 256;
  Descs[ShortStringDesc].Align := 1;
  Descs[ShortStringDesc].ShortStr := True;
end;

{ п°п╣пІя√ я│п╨п╟п╩я▐я─пҐп╬пЁп╬ я┌п╦п©я┐: High(T) я√ Low(T) пЄп╩я▐ я┌п╦п©я┐, п╟ пҐп╣ п╪п╟я│п╦п╡я┐. }
function TypeLimit(D: LongInt; Upper: Boolean): Int64;
var
  T: TTypeId;
begin
  TypeLimit := 0;
  if D < 0 then
    Exit;
  T := ScalarOf(D);
  if IsEnumerationDesc(D) then
  begin
    if Upper then
      TypeLimit := Descs[D].Hi
    else
      TypeLimit := Descs[D].Lo;
    Exit;
  end;
  case T of
    ttByte: if Upper then TypeLimit := 255 else TypeLimit := 0;
    ttShortInt: if Upper then TypeLimit := 127 else TypeLimit := -128;
    ttWord: if Upper then TypeLimit := 65535 else TypeLimit := 0;
    ttSmallInt: if Upper then TypeLimit := 32767 else TypeLimit := -32768;
    ttLongWord: if Upper then TypeLimit := 4294967295 else TypeLimit := 0;
    ttLongInt: if Upper then TypeLimit := 2147483647 else TypeLimit := -2147483648;
    ttQWord: if Upper then TypeLimit := -1 else TypeLimit := 0;
    ttInt64: if Upper then TypeLimit := $7FFFFFFFFFFFFFFF else TypeLimit := 0;
  end;
end;

function ExprOfDesc(D: LongInt): TExpr;
begin
  if IsPointerDesc(D) then
  begin
    Result := ExprOfType(ttInt64);
    Result.Cls := ecP;
    Result.TypeId := ttNone;
    Result.Desc := D;
  end
  else
  begin
    Result := ExprOfType(ScalarOf(D));
    if IsEnumerationDesc(D) or IsSetDesc(D) then
      Result.Desc := D;
  end;
end;

{ п╗п╦я─п╦пҐп╟ пЇп╠п╣я─я√пЁп╟пҐпҐя▐ пЇпҐп╟я┤п╣пҐпҐя▐: я│п╨п╟п╩я▐я─ пЇп╟ я┌п╦п©п╬п╪, п╡п╨п╟пЇя√п╡пҐп╦п╨ - п╡я√я│я√п╪ п╠п╟п╧я┌я√п╡. }
function StoreType(D: LongInt): TTypeId;
begin
  if IsPointerDesc(D) then
    StoreType := ttInt64
  else
    StoreType := ScalarOf(D);
end;

function FindOwnUserType(Offset, Length: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := 0 to UserTypeCount - 1 do
    if (UserTypes[I].Module = CompilingModule) and
       SameName(UserTypes[I].NameOffset, UserTypes[I].NameLength, Offset,
         Length) then
      Exit(I);
  FindOwnUserType := -1;
end;

{ п├п╪'я▐ я┌п╦п©я┐: я│п©п╣я─я┬я┐ п╡п╩п╟я│пҐп╣, п©п╬я┌я√п╪ пЇ я√пҐя┬п╦я┘ я┐пІп╣ пЇя√п╠я─п╟пҐп╦я┘ п╪п╬пЄя┐п╩я√п╡ - п╡я√пЄ
  п╬я│я┌п╟пҐпҐя▄п╬пЁп╬ пЄп╬ п©п╣я─я┬п╬пЁп╬. п╒п╟п╨ я│п╟п╪п╬ FPC п╠п╣я─п╣ я√п╪'я▐ пЇ п╬я│я┌п╟пҐпҐя▄п╬пЁп╬ п╪п╬пЄя┐п╩я▐ п╡ uses. }
function FindUserType(Offset, Length: LongInt): LongInt;
var
  I: LongInt;
begin
  I := FindOwnUserType(Offset, Length);
  if I >= 0 then
    Exit(I);
  for I := UserTypeCount - 1 downto 0 do
    if (UserTypes[I].Module <> CompilingModule) and
       SameName(UserTypes[I].NameOffset, UserTypes[I].NameLength, Offset,
         Length) then
      Exit(I);
  FindUserType := -1;
end;

{ пїп╦ п╪п╬пІпҐп╟ п©я─п╦я│п╡п╬я≈я┌п╦ пЇпҐп╟я┤п╣пҐпҐя▐ E пЇп╪я√пҐпҐя√п╧ я┌п╦п©я┐ T. }
function Assignable(T: TTypeId; const E: TExpr): Boolean;
begin
  Assignable := False;
  case T of
    ttBoolean: Assignable := E.Cls = ecB;
    ttChar: Assignable := E.Cls = ecC;
    ttNone: ;
  else
    if (E.Cls = ecS) or (E.Cls = ecU) then
    begin
      Assignable := True;
      if E.IsConst then
      begin
        if T = ttQWord then
          Assignable := (E.Cls = ecU) or (E.Value >= 0)
        else if E.Cls = ecU then
          Assignable := False
        else
          Assignable := (E.Value >= TypeMin(T)) and (E.Value <= TypeMax(T));
      end;
    end;
  end;
end;

function AssignableDesc(D: LongInt; const E: TExpr): Boolean;
begin
  if IsSetDesc(D) or IsSetDesc(E.Desc) then
    { п°пҐп╬пІп╦пҐп╟ п©я─п╦п╧п╪п╟я■ п╪пҐп╬пІп╦пҐя┐ я┌п╬пЁп╬ я│п╟п╪п╬пЁп╬ п╠п╟пЇп╬п╡п╬пЁп╬ я┌п╦п©я┐, п╟ п╡я│п╣ я√пҐя┬п╣
      п©п╣я─п╣п╡я√я─я▐я■я┌я▄я│я▐ я┌п╦п╪п╦ я│п╟п╪п╦п╪п╦ п©я─п╟п╡п╦п╩п╟п╪п╦, я┴п╬ пЄп╩я▐ LongWord: п╪п╟я│п╨п╟ п╪п╬пІп╣ п╠я┐я┌п╦
      я│я┌п╟п╩п╬я▌, п╬п╠я┤п╦я│п╩п╣пҐп╬я▌ я┤п╦ пЄя√п╟п©п╟пЇп╬пҐп╬п╪ я┐ п╨п╬пҐя│я┌я─я┐п╨я┌п╬я─я√. п°пҐп╬пІп╦пҐя┐ п╡ я┤п╦я│п╩п╬ пҐп╣
      п©я┐я│п╨п╟я■п╪п╬ - я├п╣ я─я√пЇпҐя√ я┌п╦п©п╦. }
    AssignableDesc := (D = E.Desc) or
      (IsSetDesc(D) and Assignable(ttLongWord, E))
  else if IsEnumerationDesc(D) then
    AssignableDesc := E.Desc = D
  else if IsEnumerationDesc(E.Desc) then
    AssignableDesc := False
  else if IsPointerDesc(D) then
    { Pointer (Target = -1) я│я┐п╪я√я│пҐп╦п╧ пЇ п╠я┐пЄя▄-я▐п╨п╦п╪ п╡п╨п╟пЇя√п╡пҐп╦п╨п╬п╪ п╡ п╬п╠п╦пЄп╡п╟ п╠п╬п╨п╦. }
    AssignableDesc := (E.Cls = ecP) and ((E.Desc = -1) or (E.Desc = D) or
      (Descs[D].Target = -1) or ((E.Desc >= 0) and (Descs[E.Desc].Target = -1)))
  else
    AssignableDesc := Assignable(ScalarOf(D), E);
end;

{ ---------- я┌п╟п╠п╩п╦я├я√ я│п╦п╪п╡п╬п╩я√п╡ ---------- }

function FindLocal(Offset, Length: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := LocalCount - 1 downto 0 do
    if SameName(Locals[I].Offset, Locals[I].Length, Offset, Length) then
      Exit(I);
  FindLocal := -1;
end;

function FindOwnGlobal(Offset, Length: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := 0 to GlobalCount - 1 do
    if (Globals[I].Module = CompilingModule) and
       SameName(Globals[I].Offset, Globals[I].Length, Offset, Length) then
      Exit(I);
  FindOwnGlobal := -1;
end;

function FindGlobal(Offset, Length: LongInt): LongInt;
var
  I: LongInt;
begin
  I := FindOwnGlobal(Offset, Length);
  if I >= 0 then
    Exit(I);
  for I := GlobalCount - 1 downto 0 do
    if (Globals[I].Module <> CompilingModule) and
       SameName(Globals[I].Offset, Globals[I].Length, Offset, Length) then
      Exit(I);
  FindGlobal := -1;
end;

function FindOwnRoutine(Offset, Length: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := 0 to RoutineCount - 1 do
    if (Routines[I].Module = CompilingModule) and
       SameName(Routines[I].Offset, Routines[I].Length, Offset, Length) then
      Exit(I);
  FindOwnRoutine := -1;
end;

function FindRoutine(Offset, Length: LongInt): LongInt;
var
  I: LongInt;
begin
  I := FindOwnRoutine(Offset, Length);
  if I >= 0 then
    Exit(I);
  for I := RoutineCount - 1 downto 0 do
    if (Routines[I].Module <> CompilingModule) and
       SameName(Routines[I].Offset, Routines[I].Length, Offset, Length) then
      Exit(I);
  FindRoutine := -1;
end;

function InFunction: Boolean;
begin
  InFunction := (Current >= 0) and Routines[Current].IsFunction;
end;

{ п≈п╪я√пҐпҐп╟ п╬п╠п╡я√пЄпҐп╬я≈ п©я√пЄп©я─п╬пЁя─п╟п╪п╦: я√п╪'я▐ п╩п╣п╨я│п╦я┤пҐп╬ п╡п╦пЄп╦п╪п╣, п╟п╩п╣ п╩п╣пІп╦я┌я▄ я┐ я┤я┐пІя√п╧
  я─п╟п╪я├я√. п▒п╣я─п╣п╪п╬ п╩п╦я┬п╣ я┌п╣, я┴п╬ я│п©я─п╟п╡пЄя√ п╩п╣пІп╦я┌я▄ я┐ я─п╟п╪я├я√ (пЇп╡п╦я┤п╟п╧пҐп╟ пЇп╪я√пҐпҐп╟ я┤п╦
  п©п╟я─п╟п╪п╣я┌я─ пЇп╟ пЇпҐп╟я┤п╣пҐпҐя▐п╪): п©п╬я│п╦п╩п╟пҐпҐя▐ п╧ я│я┌п╟п╩я√ п╩п╦я┬п╟я▌я┌я▄я│я▐ п©п╬пЇп╟ п©я√пЄп╪пҐп╬пІп╦пҐп╬я▌,
  я┴п╬п╠ пҐп╣ пЇпЁп╣пҐп╣я─я┐п╡п╟я┌п╦ я┌п╦я┘п╬ я┘п╦п╠пҐп╦п╧ п╨п╬пЄ. }
function FindOuterSymbol(Node: TAstNodeId; Offset, Length: LongInt;
  out Symbol: TSymbol): Boolean;
var
  I, K: LongInt;
begin
  FindOuterSymbol := False;
  for I := NestingLevel - 1 downto 0 do
    for K := StaticFrames[I].Count - 1 downto 0 do
      if SameName(StaticFrames[I].Locals[K].Offset,
         StaticFrames[I].Locals[K].Length, Offset, Length) then
      begin
        { п²п╟п╧п╠п╩п╦пІя┤п╣ п╩п╣п╨я│п╦я┤пҐп╣ я√п╪'я▐ пЇп╟я┌я√пҐя▌я■ пЄп╟п╩я▄я┬я√ п╬п╠п╩п╟я│я┌я√ пҐп╟п╡я√я┌я▄ я┌п╬пЄя√,
          п╨п╬п╩п╦ п╧п╬пЁп╬ я─я√пЇпҐп╬п╡п╦пЄ п©п╬п╨п╦ пҐп╣ п©я√пЄя┌я─п╦п╪п╟пҐп╦п╧. п²п╣ п©п╣я─п╣я│п╨п╟п╨я┐я■п╪п╬ я┤п╣я─п╣пЇ
          var/out я┤п╦ п©п╬я│п╦п╩п╟п╩я▄пҐп╦п╧ const-п©п╟я─п╟п╪п╣я┌я─ пЄп╬ п╬пЄпҐп╬п╧п╪п╣пҐпҐп╬я≈ пЇп╪я√пҐпҐп╬я≈
          я│я┌п╟я─я┬п╬я≈ п╬п╠п╩п╟я│я┌я√: я├п╣ пЄп╟п╩п╬ п╠ я┌п╦я┘п╬ пҐп╣п©я─п╟п╡п╦п╩я▄пҐп╣ п©я─п╦п╡'я▐пЇя┐п╡п╟пҐпҐя▐. }
        if StaticFrames[I].Locals[K].Place <> plFrame then
        begin
          Fail(ceUnsupported, Node);
          Exit(False);
        end;
        Symbol := StaticFrames[I].Locals[K];
        Symbol.Place := plStatic;
        Symbol.Level := NestingLevel - I;
        Exit(True);
      end;
end;

{ пїп╦ я√п╪'я▐ пЇп╟ п╟пЄя─п╣я│п╬я▌ - пҐп╟пЇп╡п╟ п╪п╬пЄя┐п╩я▐ я│п╣я─п╣пЄ п╡п╦пЄп╦п╪п╦я┘. п÷п╬п╡п╣я─я┌п╟я■ я√пҐпЄп╣п╨я│ п╪п╬пЄя┐п╩я▐
  п╟п╠п╬ -1. п├п╪'я▐ п╪п╬пЄя┐п╩я▐ я┤п╦я┌п╟я■п╪п╬ пЇ п╧п╬пЁп╬ я┌п╣п╨я│я┌я┐: п©п╣я─я┬п╦п╧ я√пЄп╣пҐя┌п╦я└я√п╨п╟я┌п╬я─ п©я√я│п╩я▐
  `unit`, п╨я─п╟п©п╨п╬п╡я√ я√п╪п╣пҐп╟ (wsm.memmap) - я▐п╨ п╬пЄпҐп╣ я√п╪'я▐. }
function ModuleIndexByName(Offset, Length: LongInt): LongInt;
var
  I, NameOff, NameLen: LongInt;
  Lexer: TLexer;
  Token: TToken;
begin
  ModuleIndexByName := -1;
  if ModulesNow = nil then
    Exit;
  for I := 0 to ModulesVisible - 1 do
    if ModulesNow^[I].Arena^.Nodes[ModulesNow^[I].Root].Kind = akUnit then
    begin
      LexerInit(Lexer, ModulesNow^[I].Source, ModulesNow^[I].SourceLength);
      Token := LexerNext(Lexer);
      Token := LexerNext(Lexer);
      NameOff := Token.Offset;
      NameLen := Token.Length;
      repeat
        Token := LexerNext(Lexer);
        if Token.Kind <> tkDot then
          Break;
        Token := LexerNext(Lexer);
        if Token.Kind <> tkIdentifier then
          Break;
        NameLen := Token.Offset + Token.Length - NameOff;
      until False;
      if SameName(PtrInt(ModulesNow^[I].Source) + NameOff, NameLen, Offset,
        Length) then
        Exit(I);
    end;
end;

{ `п°п╬пЄя┐п╩я▄.п├п╪'я▐` пЄп╩я▐ пЁп╩п╬п╠п╟п╩я▄пҐп╬я≈ пЇп╪я√пҐпҐп╬я≈ я┤п╦ я│я┌п╟п╩п╬я≈ я┌п╬пЁп╬ п╪п╬пЄя┐п╩я▐. FPC я┌п╟п╨
  пЄп╬пЇп╡п╬п╩я▐я■ пҐп╟пЇп╡п╟я┌п╦ п╪п╬пЄя┐п╩я▄ я▐п╡пҐп╬ - я√ я│п╟п╪п╬пЇп╠я√я─ я├я▄п╬пЁп╬ п╡пІп╦п╡п╟я■:
  `kistochka_codegen.Target := Target`. п▒п╣я─п╣п╪п╬ п╩п╦я┬п╣ пЁп╩п╬п╠п╟п╩я▄пҐп╣: п©п╬п╩п╣ пЇп╟п©п╦я│я┐
  п╧ п©я√пЄп©я─п╬пЁя─п╟п╪я┐ я─п╬пЇп╠п╦я─п╟я▌я┌я▄ я√пҐя┬я√ пЁя√п╩п╨п╦. }
function QualifiedGlobal(Node: TAstNodeId; out Symbol: TSymbol): Boolean;
var
  Base, Field, Offset, Length, Module, I: LongInt;
begin
  QualifiedGlobal := False;
  { п⌡я√п╡п╬я─я┐я┤ п╡я√пЄ `:=` п©п╟я─я│п╣я─ п╪п╬пІп╣ п╬п╠пЁп╬я─пҐя┐я┌п╦ п╡п╦я─п╟пЇ я┐ akExpression. }
  while (Node >= 0) and (Tree^.Nodes[Node].Kind = akExpression) do
    Node := Tree^.Nodes[Node].LastChild;
  if (Node < 0) or (Tree^.Nodes[Node].Kind <> akFieldExpression) then
    Exit;
  Base := Tree^.Nodes[Node].FirstChild;
  Field := Tree^.Nodes[Node].LastChild;
  if (Base < 0) or (Field < 0) or (Field = Base) then
    Exit;
  if (Tree^.Nodes[Base].Kind <> akIdentifier) or
     (Tree^.Nodes[Field].Kind <> akIdentifier) then
    Exit;
  NameSpan(Base, Offset, Length);
  Module := ModuleIndexByName(Offset, Length);
  if Module < 0 then
    Exit;
  NameSpan(Field, Offset, Length);
  for I := GlobalCount - 1 downto 0 do
    if (Globals[I].Module = Module) and
       SameName(Globals[I].Offset, Globals[I].Length, Offset, Length) then
    begin
      Symbol := Globals[I];
      Exit(True);
    end;
end;

{ пія√п╩я▄ п©я─п╦я│п╡п╬я■пҐпҐя▐ `п°п╬пЄя┐п╩я▄.п├п╪'я▐ := ...`: п©п╟я─я│п╣я─ пЄп╟я■ пЄп╡п╟ я√пЄп╣пҐя┌п╦я└я√п╨п╟я┌п╬я─п╦
  п©я√пЄя─я▐пЄ, п╟ пҐп╣ akFieldExpression. п÷я─п╦п╧п╪п╟я■п╪п╬, п╨п╬п╩п╦ п©п╣я─я┬п╣ я√п╪'я▐ - пҐп╟пЇп╡п╟
  п╡п╦пЄп╦п╪п╬пЁп╬ п╪п╬пЄя┐п╩я▐, п╟ пЄя─я┐пЁп╣ - п╧п╬пЁп╬ пЁп╩п╬п╠п╟п╩я▄пҐп╟ пЇп╪я√пҐпҐп╟. }
function QualifiedTarget(Node: TAstNodeId; out Symbol: TSymbol): Boolean;
var
  First, Second, Offset, Length, Module, I: LongInt;
begin
  QualifiedTarget := False;
  if (Node < 0) or (Tree^.Nodes[Node].Kind <> akAssignment) then
    Exit;
  First := Tree^.Nodes[Node].FirstChild;
  if First < 0 then
    Exit;
  Second := Tree^.Nodes[First].NextSibling;
  if Second < 0 then
    Exit;
  if (Tree^.Nodes[First].Kind <> akIdentifier) or
     (Tree^.Nodes[Second].Kind <> akIdentifier) then
    Exit;
  { п≈п╟ п©п╬п╩п╣п╪ п╬пЄя─п╟пЇя┐ `:=`, я√пҐп╟п╨я┬п╣ я├п╣ пҐп╣ п©я─п╬я│я┌п╣ я√п╪'я▐ я├я√п╩я√. }
  if TokenAfter(Second) <> tkAssign then
    Exit;
  NameSpan(First, Offset, Length);
  Module := ModuleIndexByName(Offset, Length);
  if Module < 0 then
    Exit;
  NameSpan(Second, Offset, Length);
  for I := GlobalCount - 1 downto 0 do
    if (Globals[I].Module = Module) and
       SameName(Globals[I].Offset, Globals[I].Length, Offset, Length) then
    begin
      Symbol := Globals[I];
      Exit(True);
    end;
end;

{ п├п╪'я▐ я┐ пЇп╪я√пҐпҐя┐ я┤п╦ я│я┌п╟п╩я┐: п╩п╬п╨п╟п╩я▄пҐп╟, пЇп╪я√пҐпҐп╟ п╬п╠п╡я√пЄпҐп╬я≈ п©я√пЄп©я─п╬пЁя─п╟п╪п╦, Result,
  п©п╬я┌я√п╪ пЁп╩п╬п╠п╟п╩я▄пҐп╟. }
{ The current source unit controls Result semantics. Files with no explicit
  mode retain the legacy ObjFPC behavior until their own migration. }
function SourceUsesFpcMode: Boolean;
var
  I, Limit: LongInt;
begin
  SourceUsesFpcMode := False;
  if (Text = nil) or (TextLength < 11) then
    Exit;
  Limit := TextLength;
  if Limit > 256 then
    Limit := 256;
  for I := 0 to Limit - 11 do
    if (Text[I] = '{') and (Text[I + 1] = '$') and
       (Text[I + 2] = 'm') and
       (Text[I + 3] = 'o') and
       (Text[I + 4] = 'd') and
       (Text[I + 5] = 'e') and (Text[I + 6] = ' ') and
       (Text[I + 7] = 'f') and
       (Text[I + 8] = 'p') and
       (Text[I + 9] = 'c') and (Text[I + 10] = '}') then
    begin
      SourceUsesFpcMode := True;
      Exit;
    end;
end;
function FindSymbol(Node: TAstNodeId; out Symbol: TSymbol): Boolean;
var
  Index, Offset, Length: LongInt;
begin
  FindSymbol := False;
  if QualifiedGlobal(Node, Symbol) then
    Exit(True);
  NameSpan(Node, Offset, Length);
  Index := FindLocal(Offset, Length);
  if Index >= 0 then
  begin
    Symbol := Locals[Index];
    Exit(True);
  end;
  if FindOuterSymbol(Node, Offset, Length, Symbol) then
    Exit(True);
  if Failure <> ceNone then
    Exit(False);
  { пё я┌я√п╩я√ я└я┐пҐп╨я├я√я≈ я≈я≈ п╡п╩п╟я│пҐп╣ я√п╪'я▐ - я┌п╣ я│п╟п╪п╣, я┴п╬ Result: FPC пЄп╬пЇп╡п╬п╩я▐я■ я√
    `F := 1`, я√ `Descs[F] := ...` пЇ я┤п╦я┌п╟пҐпҐя▐п╪ я─п╣пЇя┐п╩я▄я┌п╟я┌я┐. п▒п╣пЇ я├я√я■я≈ пЁя√п╩п╨п╦
    я┤п╦я┌п╟пҐпҐя▐ я√п╪п╣пҐя√ п╡ я√пҐпЄп╣п╨я│я√ п╡я√пЄп╪п╬п╡п╩я▐п╩п╬ ceTypeMismatch. }
  if InFunction and (Routines[Current].ResultDesc > 0) and
     (SameName(Routines[Current].Offset, Routines[Current].Length,
        Offset, Length) or
      ((not SourceUsesFpcMode) and WordIs(Offset, Length, 'result'))) then
  begin
    Symbol.Offset := PtrInt(Text) + Offset;
    Symbol.Length := Length;
    Symbol.IsConst := False;
    Symbol.Level := 0;
    if Routines[Current].ResultByRef then
    begin
      { п═п╣пЇя┐п╩я▄я┌п╟я┌-пЇп╟п©п╦я│: я┤п╦я┌п╟я■п╪п╬ я┤п╣я─п╣пЇ п©я─п╦я┘п╬п╡п╟пҐп╦п╧ п╡п╨п╟пЇя√п╡пҐп╦п╨, я▐п╨п╦п╧
        п╩п╣пІп╦я┌я▄ п╬пЄя─п╟пЇя┐ пЇп╟ пЇп╡п╦я┤п╟п╧пҐп╦п╪п╦ п╟я─пЁя┐п╪п╣пҐя┌п╟п╪п╦. }
      Symbol.Place := plReference;
      Symbol.Displacement := 16 + 8 * Routines[Current].ParameterCount;
    end
    else
    begin
      Symbol.Place := plFrame;
      Symbol.Displacement := ResultSlot;
    end;
    Symbol.TypeId := ScalarOf(Routines[Current].ResultDesc);
    Symbol.Desc := Routines[Current].ResultDesc;
    Symbol.ReadOnly := False;
    Exit(True);
  end;
  Index := FindGlobal(Offset, Length);
  if Index >= 0 then
  begin
    Symbol := Globals[Index];
    FindSymbol := True;
  end;
end;

function IsLoopVariable(Place: TPlace; Displacement: LongInt): Boolean;
var
  I: LongInt;
begin
  IsLoopVariable := False;
  for I := 0 to LoopCount - 1 do
    if (Loops[I].Place = Place) and (Loops[I].Displacement = Displacement) then
      Exit(True);
end;

{ ---------- пЄп╬я│я┌я┐п© пЄп╬ пЇп╪я√пҐпҐп╦я┘ ---------- }

{ r10 := п╡п╨п╟пЇя√п╡пҐп╦п╨ пҐп╟ я─п╟п╪п╨я┐ п©я√пЄп©я─п╬пЁя─п╟п╪п╦ Level я─я√п╡пҐя√п╡ п╡п╦я┴п╣ п©п╬я┌п╬я┤пҐп╬я≈.
  п⌡п╟пҐя├я▌пЁ п╩п╟пҐп╬п╨: п╨п╬пІпҐп╟ я─п╟п╪п╨п╟ я┌я─п╦п╪п╟я■ п╠п╟я┌я▄п╨я√п╡я│я▄п╨я┐ я┐ я│п╡п╬я■п╪я┐ я│п╩п╬я┌я√. }
procedure EmitStaticFrame(Level: LongInt);
var
  I, R: LongInt;
begin
  Emit3($49, $89, $EA);                  { mov r10, rbp }
  R := Current;
  for I := 1 to Level do
  begin
    Emit3($4D, $8B, $92);                { mov r10, [r10+d32] }
    EmitNumber(LongWord(Routines[R].StaticLinkSlot), 4);
    R := Routines[R].ParentRoutine;
  end;
end;

{ п п╬п╪п╟пҐпЄп╟ пЇ п╬п©п╣я─п╟пҐпЄп╬п╪ п©п╟п╪'я▐я┌я√ [r15+d], [rbp+d], [[rbp+d]] п╟п╠п╬ [[r10+d]].
  п═п╣пЁя√я│я┌я─ - пЇп╟п╡пІпЄп╦ rax (п©п╬п╩п╣ reg = 0), я√пҐя┬я√ п╡п╦п©п╟пЄп╨п╦ пЇп╟пЄп╟я▌я┌я▄ Reg. }
procedure MemoryInstruction(Prefix66, Wide: Boolean; Opcode1, Opcode2: Byte;
  Reg: Byte; Place: TPlace; Displacement: LongInt; Level: LongInt);
var
  Rex: Byte;
begin
  if Level > 0 then
    EmitStaticFrame(Level);
  if Place = plReference then
  begin
    if Level > 0 then
    begin
      Emit3($49, $8B, $8A);              { mov rcx, [r10+d32] }
      EmitNumber(LongWord(Displacement), 4);
    end
    else
    begin
      Emit3($48, $8B, $8D);              { mov rcx, [rbp+d32] }
      EmitNumber(LongWord(Displacement), 4);
    end;
  end;
  if Prefix66 then
    Emit($66);
  Rex := 0;
  if Wide then
    Rex := $48;
  if Place in [plGlobal, plStatic] then
    Rex := Rex or $41;
  if Rex <> 0 then
    Emit(Rex);
  Emit(Opcode1);
  if Opcode2 <> 0 then
    Emit(Opcode2);
  case Place of
    plGlobal: Emit($87 or (Reg shl 3));
    plFrame: Emit($85 or (Reg shl 3));
    plReference: Emit($01 or (Reg shl 3));
    plStatic: Emit($82 or (Reg shl 3));
  end;
  if Place <> plReference then
    EmitNumber(LongWord(Displacement), 4);
end;

procedure EmitLoad(T: TTypeId; Place: TPlace; Displacement: LongInt;
  Level: LongInt);
begin
  { п≈п╟п©п╦я│ я√ я┤п╦я┌п╟пҐпҐя▐ я┌п╬пЁп╬ я│п╟п╪п╬пЁп╬ я│п╩п╬я┌п╟ п©п╬я│п©я√п╩я▄: пЇпҐп╟я┤п╣пҐпҐя▐ п╡пІп╣ п╡ rax, я┌п╬пІ
    я┤п╦я┌п╟я┌п╦ п©п╟п╪'я▐я┌я▄ пЇп╟п╧п╡п╣ - п╩п╦я┬п╟я■я┌я▄я│я▐ я┌я√п╩я▄п╨п╦ я─п╬пЇя┬п╦я─п╦я┌п╦ п╧п╬пЁп╬ пЄп╬ я─п╬пЇя─я▐пЄпҐп╬я│я┌я√
    я┤п╦я┌п╟пҐпҐя▐. п≈пҐп╟п╨п╬п╡я√ п╡я┐пЇя▄п╨я√ я┌п╦п©п╦ я─п╬пЇя┬п╦я─я▌я▌я┌я▄я│я▐ п╟пІ пЄп╬ 64 п╠я√я┌я√п╡ (Rex.W):
    я√пҐп╟п╨я┬п╣ SmallInt 32767 + 1 п©я√я│п╩я▐ я│п╨п╩п╣я▌п╡п╟пҐпҐя▐ я│я┌п╟п╡ п╠п╦ пЄп╬пЄп╟я┌пҐп╦п╪. п▓я√п╨пҐп╬
    я│п╨п╦пЄп╟я▌я┌я▄ п╠я┐пЄя▄-я▐п╨п╟ п╣п╪я√я│я√я▐ (Size пЇя─п╬я│я┌п╟я■), п╪я√я┌п╨п╟ п©п╣я─п╣я┘п╬пЄя┐ (Land), пЇп╟п©п╦я│
    п╡ я√пҐя┬п╣ п╪я√я│я├п╣ я√ п╡я┘я√пЄ я┐ я├п╦п╨п╩, я┌п╬п╪я┐ "п©п╬я│п©я√п╩я▄" я┌я┐я┌ п╬пЇпҐп╟я┤п╟я■ я│п©я─п╟п╡пЄя√ п©п╬я│п©я√п╩я▄. }
  if (LastStoreEnd = Size) and (LastStoreType = T) and
     (LastStorePlace = Place) and (LastStoreDisp = Displacement) and
     ((Place = plGlobal) or (Place = plFrame)) then
  begin
    LastStoreEnd := -1;
    case T of
      ttByte, ttBoolean, ttChar: Emit3($0F, $B6, $C0);   { movzx eax, al }
      ttShortInt: Emit4($48, $0F, $BE, $C0);             { movsx rax, al }
      ttWord: Emit3($0F, $B7, $C0);                      { movzx eax, ax }
      ttSmallInt: Emit4($48, $0F, $BF, $C0);             { movsx rax, ax }
      ttLongWord: Emit2($89, $C0);                       { mov eax, eax }
      ttLongInt: Emit3($48, $63, $C0);                   { movsxd rax, eax }
    else
      begin
        { 64-п╠я√я┌пҐп╣ я┤п╦я┌п╟пҐпҐя▐: rax пҐп╣ пЇп╪я√пҐп╦п╡я│я▐ - я┤п╦я┌п╟я┌п╦ пҐя√я┤п╬пЁп╬. }
      end;
    end;
    Exit;
  end;
  case T of
    ttByte, ttBoolean, ttChar:
      MemoryInstruction(False, False, $0F, $B6, 0, Place, Displacement, Level);
    ttShortInt:
      MemoryInstruction(False, True, $0F, $BE, 0, Place, Displacement, Level);
    ttWord:
      MemoryInstruction(False, False, $0F, $B7, 0, Place, Displacement, Level);
    ttSmallInt:
      MemoryInstruction(False, True, $0F, $BF, 0, Place, Displacement, Level);
    ttLongWord:
      MemoryInstruction(False, False, $8B, 0, 0, Place, Displacement, Level);
    ttLongInt:
      MemoryInstruction(False, True, $63, 0, 0, Place, Displacement, Level);
  else
    MemoryInstruction(False, True, $8B, 0, 0, Place, Displacement, Level);
  end;
end;

procedure EmitStore(T: TTypeId; Place: TPlace; Displacement: LongInt;
  Level: LongInt);
begin
  case T of
    ttByte, ttBoolean, ttChar, ttShortInt:
      MemoryInstruction(False, False, $88, 0, 0, Place, Displacement, Level);
    ttWord, ttSmallInt:
      MemoryInstruction(True, False, $89, 0, 0, Place, Displacement, Level);
    ttLongWord, ttLongInt:
      MemoryInstruction(False, False, $89, 0, 0, Place, Displacement, Level);
  else
    MemoryInstruction(False, True, $89, 0, 0, Place, Displacement, Level);
  end;
  LastStoreEnd := Size;
  LastStorePlace := Place;
  LastStoreDisp := Displacement;
  LastStoreType := T;
end;

procedure EmitAddress(Place: TPlace; Displacement: LongInt;
  Level: LongInt);
begin
  if Level > 0 then
    EmitStaticFrame(Level);
  case Place of
    plGlobal: Emit3($49, $8D, $87);      { lea rax, [r15+d32] }
    plFrame: Emit3($48, $8D, $85);       { lea rax, [rbp+d32] }
    plReference: Emit3($48, $8B, $85);   { mov rax, [rbp+d32] }
    plStatic: Emit3($49, $8D, $82);      { lea rax, [r10+d32] }
  end;
  EmitNumber(LongWord(Displacement), 4);
end;

{ п≈п╟пҐя┐п╩п╦я┌п╦ Slots п╡п╬я│я▄п╪п╦п╠п╟п╧я┌п╬п╡п╦я┘ я│п╩п╬я┌я√п╡, я┴п╬ п╩п╣пІп╟я┌я▄ пҐп╦пІя┤п╣ п╠п╟пЇп╦. }
procedure EmitZeroSlots(Place: TPlace; Slots: LongInt);
begin
  if Slots <= 0 then
    Exit;
  if Place = plGlobal then
    Emit3($49, $8D, $BF)                 { lea rdi, [r15+d32] }
  else
    Emit3($48, $8D, $BD);                { lea rdi, [rbp+d32] }
  EmitNumber(LongWord(-8 * Slots), 4);
  Emit($B9);                             { mov ecx, slots }
  EmitNumber(Slots, 4);
  Emit2($31, $C0);                       { xor eax, eax }
  Emit3($F3, $48, $AB);                  { rep stosq }
end;

{ п÷я─п╬я┤п╦я┌п╟я┌п╦ пЇпҐп╟я┤п╣пҐпҐя▐ пЇп╟ п╟пЄя─п╣я│п╬я▌ п╡ rax. }
procedure EmitLoadAtRax(T: TTypeId);
begin
  case T of
    ttByte, ttBoolean, ttChar: Emit3($0F, $B6, $00);
    ttShortInt: Emit4($48, $0F, $BE, $00);
    ttWord: Emit3($0F, $B7, $00);
    ttSmallInt: Emit4($48, $0F, $BF, $00);
    ttLongWord: Emit2($8B, $00);
    ttLongInt: Emit3($48, $63, $00);
  else
    Emit3($48, $8B, $00);
  end;
end;

{ п≈п╟п©п╦я│п╟я┌п╦ rax пЇп╟ п╟пЄя─п╣я│п╬я▌ п╡ rcx. }
procedure EmitStoreAtRcx(T: TTypeId);
begin
  case T of
    ttByte, ttBoolean, ttChar, ttShortInt: Emit2($88, $01);
    ttWord, ttSmallInt: Emit3($66, $89, $01);
    ttLongWord, ttLongInt: Emit2($89, $01);
  else
    Emit3($48, $89, $01);
  end;
end;

procedure EmitReturn;
begin
  if InFunction then
  begin
    if Routines[Current].ResultByRef then
      EmitLoad(ttInt64, plFrame, 16 + 8 * Routines[Current].ParameterCount, 0)
    else
      EmitLoad(StoreType(Routines[Current].ResultDesc), plFrame, ResultSlot, 0);
  end;
  Emit3($48, $89, $EC);                  { mov rsp, rbp }
  Emit2($5D, $C3);                       { pop rbp; ret }
end;

{ ---------- я│я┌п╟п╩я√ ---------- }

function ClassIsInt(Cls: TClass): Boolean;
begin
  ClassIsInt := (Cls = ecS) or (Cls = ecU);
end;

{ п п╩п╟я│ я─п╣пЇя┐п╩я▄я┌п╟я┌я┐ п╟я─п╦я└п╪п╣я┌п╦п╨п╦ пЄп╡п╬я┘ я├я√п╩п╦я┘; False, я▐п╨я┴п╬ п©п╬я■пЄпҐп╟пҐпҐя▐ пҐп╣ п©п╣я─п╣п╡я√я─п╣пҐп╣. }
function CombineInts(const L, R: TExpr; out Cls: TClass;
  AllowMixed: Boolean): Boolean;
begin
  CombineInts := True;
  Cls := ecS;
  if (L.Cls = ecU) and (R.Cls = ecU) then
    Cls := ecU
  else if (L.Cls = ecU) and R.IsConst and (R.Value >= 0) then
    Cls := ecU
  else if (R.Cls = ecU) and L.IsConst and (L.Value >= 0) then
    Cls := ecU
  else if (L.Cls = ecU) or (R.Cls = ecU) then
  begin
    { п≈п╪я√я┬п╟пҐп╣ пЇпҐп╟п╨п╬п╡п╬-п╠п╣пЇпЇпҐп╟п╨п╬п╡п╣. пё п÷п·п═п├п▓п²п╞п²п²п├ п╡п╬пҐп╬ п╩п╦я┬п╟я■я┌я▄я│я▐
      пЇп╟п╠п╬я─п╬пҐп╣пҐп╦п╪: пҐп╣пЇя─п╬пЇя┐п╪я√п╩п╬, я┤п╦ Q > I пЇпҐп╟п╨п╬п╡п╣, я┤п╦ п╠п╣пЇпЇпҐп╟п╨п╬п╡п╣ -
      пҐп╟ я├п╣ я■ refuse_mixed_unsigned. п▓ п░п═п≤пєп°п∙п╒п≤піп├ FPC пЄп╟я■ пЇпҐп╟п╨п╬п╡п╦п╧
      я─п╣пЇя┐п╩я▄я┌п╟я┌ (п©п╣я─п╣п╡я√я─п╣пҐп╬: QWord(10) + LongInt(-1) = 9, пҐп╣ 2^64-1),
      я┌п╬пІ я┌п╟п╪ пЇп╡п╬пЄп╦п╪п╬ пЄп╬ ecS. }
    if AllowMixed then
      Cls := ecS
    else
      CombineInts := False;
  end;
end;

function FoldBinary(Op: LongInt; const L, R: TExpr; out Res: TExpr;
  Node: TAstNodeId): Boolean;
var
  Cls: TClass;
  A, B, V: Int64;
  Unsigned: Boolean;
begin
  FoldBinary := False;
  A := L.Value;
  B := R.Value;
  if ClassIsInt(L.Cls) and ClassIsInt(R.Cls) then
  begin
    if not CombineInts(L, R, Cls, (Op <> Ord(tkEqual)) and
       (Op <> Ord(tkNotEqual)) and (Op <> Ord(tkLess)) and
       (Op <> Ord(tkGreater)) and (Op <> Ord(tkLessEqual)) and
       (Op <> Ord(tkGreaterEqual))) then
      Exit;
    Unsigned := Cls = ecU;
    if Op = Ord(tkPlus) then Res := ConstExprOf(Cls, A + B)
    else if Op = Ord(tkMinus) then Res := ConstExprOf(Cls, A - B)
    else if Op = Ord(tkStar) then Res := ConstExprOf(Cls, A * B)
    else if (Op = Ord(tkDiv)) or (Op = Ord(tkMod)) then
    begin
      if B = 0 then
      begin
        Fail(ceNumberRange, Node);
        Exit(True);
      end;
      if Unsigned then
      begin
        if Op = Ord(tkDiv) then V := Int64(QWord(A) div QWord(B))
        else V := Int64(QWord(A) mod QWord(B));
      end
      else if Op = Ord(tkDiv) then
        V := A div B
      else
        V := A mod B;
      Res := ConstExprOf(Cls, V);
    end
    else if Op = Ord(tkAnd) then Res := ConstExprOf(Cls, A and B)
    else if Op = Ord(tkOr) then Res := ConstExprOf(Cls, A or B)
    else if Op = Ord(tkXor) then Res := ConstExprOf(Cls, A xor B)
    else if Op = Ord(tkShl) then
    begin
      if (B < 0) or (B > 62) or (A < 0) then
        Exit;
      Res := ConstExprOf(Cls, A shl B);
    end
    else if Op = Ord(tkShr) then
    begin
      if (B < 0) or (B > 62) or (A < 0) then
        Exit;
      Res := ConstExprOf(Cls, A shr B);
    end
    else
    begin
      if Unsigned then
      begin
        if Op = Ord(tkEqual) then V := Ord(QWord(A) = QWord(B))
        else if Op = Ord(tkNotEqual) then V := Ord(QWord(A) <> QWord(B))
        else if Op = Ord(tkLess) then V := Ord(QWord(A) < QWord(B))
        else if Op = Ord(tkLessEqual) then V := Ord(QWord(A) <= QWord(B))
        else if Op = Ord(tkGreater) then V := Ord(QWord(A) > QWord(B))
        else if Op = Ord(tkGreaterEqual) then V := Ord(QWord(A) >= QWord(B))
        else Exit;
      end
      else
      begin
        if Op = Ord(tkEqual) then V := Ord(A = B)
        else if Op = Ord(tkNotEqual) then V := Ord(A <> B)
        else if Op = Ord(tkLess) then V := Ord(A < B)
        else if Op = Ord(tkLessEqual) then V := Ord(A <= B)
        else if Op = Ord(tkGreater) then V := Ord(A > B)
        else if Op = Ord(tkGreaterEqual) then V := Ord(A >= B)
        else Exit;
      end;
      Res := ConstExprOf(ecB, V);
    end;
    Exit(True);
  end;

  if (L.Cls = ecB) and (R.Cls = ecB) then
  begin
    if Op = Ord(tkAnd) then Res := ConstExprOf(ecB, A and B)
    else if Op = Ord(tkOr) then Res := ConstExprOf(ecB, A or B)
    else if Op = Ord(tkXor) then Res := ConstExprOf(ecB, A xor B)
    else if Op = Ord(tkEqual) then Res := ConstExprOf(ecB, Ord(A = B))
    else if Op = Ord(tkNotEqual) then Res := ConstExprOf(ecB, Ord(A <> B))
    else Exit;
    Exit(True);
  end;

  if (L.Cls = ecC) and (R.Cls = ecC) then
  begin
    if Op = Ord(tkEqual) then V := Ord(A = B)
    else if Op = Ord(tkNotEqual) then V := Ord(A <> B)
    else if Op = Ord(tkLess) then V := Ord(A < B)
    else if Op = Ord(tkLessEqual) then V := Ord(A <= B)
    else if Op = Ord(tkGreater) then V := Ord(A > B)
    else if Op = Ord(tkGreaterEqual) then V := Ord(A >= B)
    else Exit;
    Res := ConstExprOf(ecB, V);
    FoldBinary := True;
  end;
end;

{ п≈пҐп╟я┤п╣пҐпҐя▐ я│я┌п╟п╩п╬пЁп╬ п╡п╦я─п╟пЇя┐. False - п╡п╦я─п╟пЇ пҐп╣ я│я┌п╟п╩п╟ (п╟п╩п╣ п╧ пҐп╣ п©п╬п╪п╦п╩п╨п╟). }
{ п≈пҐп╟я┤п╣пҐпҐя▐, п╬п╠я─я√пЇп╟пҐп╣ пЄп╬ я─п╬пЇя─я▐пЄпҐп╬я│я┌я√ я┌п╦п©я┐ T пЇ я─п╬пЇя┬п╦я─п╣пҐпҐя▐п╪ пЇп╟ п╧п╬пЁп╬ пЇпҐп╟п╨п╬п╪. }
function WrapToType(T: TTypeId; Value: Int64): Int64;
begin
  case T of
    ttByte, ttChar: WrapToType := Byte(Value);
    ttWord: WrapToType := Word(Value);
    ttLongWord: WrapToType := LongWord(Value);
    ttShortInt: WrapToType := ShortInt(Value);
    ttSmallInt: WrapToType := SmallInt(Value);
    ttLongInt: WrapToType := LongInt(Value);
  else
    WrapToType := Value;
  end;
end;

function IsCastTarget(T: TTypeId): Boolean;
begin
  IsCastTarget := (T <> ttNone) and (T <> ttBoolean);
end;

function IsComparison(Op: LongInt): Boolean; forward;
function IsSetLiteralNode(Node: TAstNodeId): Boolean; forward;

function TryConst(Node: TAstNodeId; out E: TExpr): Boolean;
var
  Operand, Callee, Argument: TAstNodeId;
  L, R, X: TExpr;
  Symbol: TSymbol;
  Op, Offset, Length: LongInt;
  Mask: Int64;
  Bit: Int64;
  AllConst: Boolean;
begin
  TryConst := False;
  if (Failure <> ceNone) or (Node < 0) then
    Exit;
  Op := Tree^.Nodes[Node].OperatorCode;
  case Tree^.Nodes[Node].Kind of
    akExpression:
      if Tree^.Nodes[Node].OperatorCode = Ord(tkLBracket) then
      begin
        { п║я┌п╟п╩п╟ п╪пҐп╬пІп╦пҐп╟ [a, b, ...]: п╠я√я┌п╬п╡п╟ п╪п╟я│п╨п╟. }
        Mask := 0;
        AllConst := True;
        Operand := Tree^.Nodes[Node].FirstChild;
        while Operand >= 0 do
        begin
          { п■я√п╟п©п╟пЇп╬пҐ lo..hi я┐ п╨п╬пҐя│я┌я─я┐п╨я┌п╬я─я√ п╪пҐп╬пІп╦пҐп╦ - я├п╣ п╡я│я√ п╠я√я┌п╦ п╡я√пЄ lo пЄп╬ hi. }
          if (Tree^.Nodes[Operand].Kind = akBinaryExpression) and
             (Tree^.Nodes[Operand].OperatorCode = Ord(tkRange)) and
             TryConst(Tree^.Nodes[Operand].FirstChild, L) and
             TryConst(Tree^.Nodes[Operand].LastChild, R) and
             (L.Value >= 0) and (R.Value < 32) and (L.Value <= R.Value) then
          begin
            Bit := L.Value;
            while Bit <= R.Value do
            begin
              Mask := Mask or (Int64(1) shl Bit);
              Inc(Bit);
            end;
          end
          else if TryConst(Operand, L) and (L.Value >= 0) and (L.Value < 32) then
            Mask := Mask or (Int64(1) shl L.Value)
          else
            AllConst := False;
          Operand := Tree^.Nodes[Operand].NextSibling;
        end;
        if AllConst then
        begin
          { п°п╟я│п╨п╟ - пЇпҐп╟я┤п╣пҐпҐя▐ LongWord: п╠я√я┌ 31 я┴п╣ пЄп╬пЄп╟я┌пҐп╦п╧, я┌п╬пІ п╨п╩п╟я│
            пЇпҐп╟п╨п╬п╡п╦п╧. п≈ ecU п©я─п╦я│п╡п╬я■пҐпҐя▐ п╪пҐп╬пІп╦пҐя√ п╡я√пЄя┘п╦п╩я▐п╩п╬я│я▐ п╠:
            Assignable пҐп╣ п©я┐я│п╨п╟я■ п╠п╣пЇпЇпҐп╟п╨п╬п╡я┐ я│я┌п╟п╩я┐ п╡ пІп╬пЄп╣пҐ я┌п╦п©, п╨я─я√п╪ QWord. }
          E := ConstExprOf(ecS, Mask);
          TryConst := True;
        end;
      end
      else
        TryConst := TryConst(Tree^.Nodes[Node].LastChild, E);

    akSetLiteral:
      begin
        { п║я┌п╟п╩п╟ п╪пҐп╬пІп╦пҐп╟: п╠я√я┌п╬п╡п╟ п╪п╟я│п╨п╟ пЇя√ я│я┌п╟п╩п╦я┘ п╣п╩п╣п╪п╣пҐя┌я√п╡. }
        Mask := 0;
        Operand := Tree^.Nodes[Node].FirstChild;
        AllConst := True;
        while Operand >= 0 do
        begin
          { п■я√п╟п©п╟пЇп╬пҐ lo..hi я┐ п╨п╬пҐя│я┌я─я┐п╨я┌п╬я─я√ п╪пҐп╬пІп╦пҐп╦ - я├п╣ п╡я│я√ п╠я√я┌п╦ п╡я√пЄ lo пЄп╬ hi. }
          if (Tree^.Nodes[Operand].Kind = akBinaryExpression) and
             (Tree^.Nodes[Operand].OperatorCode = Ord(tkRange)) and
             TryConst(Tree^.Nodes[Operand].FirstChild, L) and
             TryConst(Tree^.Nodes[Operand].LastChild, R) and
             (L.Value >= 0) and (R.Value < 32) and (L.Value <= R.Value) then
          begin
            Bit := L.Value;
            while Bit <= R.Value do
            begin
              Mask := Mask or (Int64(1) shl Bit);
              Inc(Bit);
            end;
          end
          else if TryConst(Operand, L) and (L.Value >= 0) and (L.Value < 32) then
            Mask := Mask or (Int64(1) shl L.Value)
          else
            AllConst := False;
          Operand := Tree^.Nodes[Operand].NextSibling;
        end;
        if AllConst then
        begin
          { п°п╟я│п╨п╟ - пЇпҐп╟я┤п╣пҐпҐя▐ LongWord: п╠я√я┌ 31 я┴п╣ пЄп╬пЄп╟я┌пҐп╦п╧, я┌п╬пІ п╨п╩п╟я│
            пЇпҐп╟п╨п╬п╡п╦п╧. п≈ ecU п©я─п╦я│п╡п╬я■пҐпҐя▐ п╪пҐп╬пІп╦пҐя√ п╡я√пЄя┘п╦п╩я▐п╩п╬я│я▐ п╠:
            Assignable пҐп╣ п©я┐я│п╨п╟я■ п╠п╣пЇпЇпҐп╟п╨п╬п╡я┐ я│я┌п╟п╩я┐ п╡ пІп╬пЄп╣пҐ я┌п╦п©, п╨я─я√п╪ QWord. }
          E := ConstExprOf(ecS, Mask);
          TryConst := True;
        end;
      end;

    akIntegerLiteral:
      begin
        if Tree^.Nodes[Node].Value > QWord(9223372036854775807) then
          E := ConstExprOf(ecU, Int64(Tree^.Nodes[Node].Value))
        else
          E := ConstExprOf(ecS, Int64(Tree^.Nodes[Node].Value));
        TryConst := True;
      end;

    akCharacterLiteral:
      begin
        E := ConstExprOf(ecC, Int64(Tree^.Nodes[Node].Value));
        TryConst := True;
      end;

    akBooleanLiteral:
      begin
        E := ConstExprOf(ecB, Int64(Tree^.Nodes[Node].Value));
        TryConst := True;
      end;

    akNilLiteral:
      begin
        E := ConstExprOf(ecP, 0);
        TryConst := True;
      end;

    akIdentifier:
      if FindSymbol(Node, Symbol) and Symbol.IsConst then
      begin
        E := Symbol.ConstExpr;
        TryConst := True;
      end;

    akUnaryExpression:
      begin
        Operand := Tree^.Nodes[Node].FirstChild;
        if not TryConst(Operand, X) then
          Exit;
        if Op = Ord(tkMinus) then
        begin
          if X.Cls <> ecS then
            Exit;
          E := ConstExprOf(ecS, -X.Value);
          TryConst := True;
        end
        else if Op = Ord(tkPlus) then
        begin
          if not ClassIsInt(X.Cls) then
            Exit;
          E := X;
          TryConst := True;
        end
        else if Op = Ord(tkNot) then
        begin
          if X.Cls = ecB then
            E := ConstExprOf(ecB, X.Value xor 1)
          else if X.Cls = ecS then
            E := ConstExprOf(ecS, not X.Value)
          else
            Exit;
          TryConst := True;
        end;
      end;

    akBinaryExpression:
      begin
        { п п╬пҐя│я┌я─я┐п╨я┌п╬я─ п╪пҐп╬пІп╦пҐп╦ п©я─п╟п╡п╬я─я┐я┤ я┤п╦ п╩я√п╡п╬я─я┐я┤: + - * пЄп╟п╩п╦ п╠ я├я√п╩я┐
          п╟я─п╦я└п╪п╣я┌п╦п╨я┐. п╔п╟п╧ я├п╣ п╡п╦я─я√я┬я┐я■ Binary, п╟ пҐп╣ пЇпЁп╬я─я┌п╨п╟. }
        if ((Op = Ord(tkPlus)) or (Op = Ord(tkMinus)) or
            (Op = Ord(tkStar))) and
           (IsSetLiteralNode(Tree^.Nodes[Node].FirstChild) or
            IsSetLiteralNode(Tree^.Nodes[Node].LastChild)) then
          Exit;
        if not TryConst(Tree^.Nodes[Node].FirstChild, L) then
          Exit;
        if not TryConst(Tree^.Nodes[Node].LastChild, R) then
          Exit;
        if IsEnumerationDesc(L.Desc) or IsEnumerationDesc(R.Desc) then
        begin
          { п·п©п╣я─п╟пҐпЄ п╠п╣пЇ пЄп╣я│п╨я─п╦п©я┌п╬я─п╟ - я┌п╦п©я√пЇп╬п╡п╟пҐп╟ я│я┌п╟п╩п╟ п©п╣я─п╣п╩я√п╨я┐; я≈я≈
            пЇпҐп╟я┤п╣пҐпҐя▐ я√ я■ п©п╬я─я▐пЄп╨п╬п╡п╦п╪ пҐп╬п╪п╣я─п╬п╪, я┌п╬пІ п╡п╬пҐп╟ я│я┐п╪я√я│пҐп╟ пЇ п╠я┐пЄя▄-я▐п╨п╦п╪
            п©п╣я─п╣п╩я√п╨п╬п╪. п≈п╠я√пЁя┐ пЄп╣я│п╨я─п╦п©я┌п╬я─я√п╡ п╡п╦п╪п╟пЁп╟я■п╪п╬ п╩п╦я┬п╣ я┌п╬пЄя√, п╨п╬п╩п╦ п╡я√пҐ
            я■ п╡ п·п▒п·п╔. }
          if not IsComparison(Op) or
             ((L.Desc >= 0) and (R.Desc >= 0) and (L.Desc <> R.Desc)) then
          begin
            Fail(ceTypeMismatch, Node);
            Exit;
          end;
        end;
        TryConst := FoldBinary(Op, L, R, E, Node);
      end;

    akCallExpression:
      begin
        Callee := Tree^.Nodes[Node].FirstChild;
        Argument := Tree^.Nodes[Callee].NextSibling;
        if (Argument < 0) or (Tree^.Nodes[Argument].NextSibling >= 0) then
          Exit;
        if NameIs(Callee, 'sizeof') then
        begin
          { `SizeOf(P^)` - я─п╬пЇп╪я√я─ я├я√п╩я√ п╡п╨п╟пЇя√п╡пҐп╦п╨п╟, п╟ пҐп╣ я│п╟п╪п╬пЁп╬ п╡п╨п╟пЇя√п╡пҐп╦п╨п╟.
            пєп╬я─п╪п╟ пЇ я▐пЄя─п╟: `FillChar(Block^, SizeOf(Block^), 0)`. }
          if Tree^.Nodes[Argument].Kind = akDereferenceExpression then
          begin
            Operand := Tree^.Nodes[Argument].FirstChild;
            if (Operand < 0) or
               (Tree^.Nodes[Operand].Kind <> akIdentifier) or
               not FindSymbol(Operand, Symbol) or
               not IsPointerDesc(Symbol.Desc) or
               (Descs[Symbol.Desc].Target < 0) then
              Exit;
            E := ConstExprOf(ecS, Descs[Descs[Symbol.Desc].Target].Size);
            TryConst := True;
            Exit;
          end;
          if (Tree^.Nodes[Argument].Kind <> akIdentifier) and
             (Tree^.Nodes[Argument].Kind <> akNamedType) then
            Exit;
          NameSpan(Argument, Offset, Length);
          if FindSymbol(Argument, Symbol) and not Symbol.IsConst then
            E := ConstExprOf(ecS, Descs[Symbol.Desc].Size)
          else if FindUserType(Offset, Length) >= 0 then
            E := ConstExprOf(ecS,
              Descs[UserTypes[FindUserType(Offset, Length)].Desc].Size)
          else if TypeByName(Offset, Length) <> ttNone then
            E := ConstExprOf(ecS, TypeSize(TypeByName(Offset, Length)))
          else
            Exit;
          TryConst := True;
        end
        else if NameIs(Callee, 'ord') and TryConst(Argument, X) then
        begin
          if (X.Cls = ecU) and not IsEnumerationDesc(X.Desc) then
            Exit;
          E := ConstExprOf(ecS, X.Value);
          TryConst := True;
        end
        else if NameIs(Callee, 'chr') and TryConst(Argument, X) then
        begin
          if (X.Cls <> ecS) or (X.Value < 0) or (X.Value > 255) then
            Exit;
          E := ConstExprOf(ecC, X.Value);
          TryConst := True;
        end
        else if IsCastTarget(TypeByName(Tree^.Nodes[Callee].StartOffset,
          NodeLength(Callee))) and TryConst(Argument, X) and
          ((X.Cls = ecS) or (X.Cls = ecU) or (X.Cls = ecC)) then
        begin
          { п÷я─п╦п╡п╣пЄп╣пҐпҐя▐ я│я┌п╟п╩п╬я≈: LongWord($564D5868), QWord(1). }
          E := ExprOfType(TypeByName(Tree^.Nodes[Callee].StartOffset,
            NodeLength(Callee)));
          E.IsConst := True;
          E.Value := WrapToType(E.TypeId, X.Value);
          TryConst := True;
        end;
      end;
  end;
end;

{ ---------- п╡п╦я─п╟пЇп╦ ---------- }

function Expression(Node: TAstNodeId): TExpr; forward;

{ ---------- я│п╨п╩п╟пЄп╣пҐя√ я┌п╦п©п╦ ---------- }

function AlignUp(Value, Align: LongInt): LongInt;
begin
  AlignUp := ((Value + Align - 1) div Align) * Align;
end;

function NamedTypeDesc(Node: TAstNodeId): LongInt;
var
  Offset, Length, Index: LongInt;
begin
  Offset := Tree^.Nodes[Node].StartOffset;
  Length := NodeLength(Node);
  while (Length > 0) and (Text[Offset + Length - 1] <= ' ') do
    Dec(Length);
  if TypeByName(Offset, Length) <> ttNone then
    Exit(Ord(TypeByName(Offset, Length)));
  { п║я┌п╟пҐпЄп╟я─я┌пҐя√ п╡п╨п╟пЇя√п╡пҐп╦п╨п╦ FPC пҐп╟ я│п╨п╟п╩я▐я─п╦: PByte = ^Byte я┌п╬я┴п╬. }
  if WordIs(Offset, Length, 'pointer') then Exit(PointerTo(-1, Node));
  if WordIs(Offset, Length, 'pbyte') then Exit(PointerTo(Ord(ttByte), Node));
  if WordIs(Offset, Length, 'pword') then Exit(PointerTo(Ord(ttWord), Node));
  if WordIs(Offset, Length, 'plongword') then Exit(PointerTo(Ord(ttLongWord), Node));
  if WordIs(Offset, Length, 'pdword') then Exit(PointerTo(Ord(ttLongWord), Node));
  if WordIs(Offset, Length, 'pqword') then Exit(PointerTo(Ord(ttQWord), Node));
  if WordIs(Offset, Length, 'plongint') then Exit(PointerTo(Ord(ttLongInt), Node));
  if WordIs(Offset, Length, 'pint64') then Exit(PointerTo(Ord(ttInt64), Node));
  if WordIs(Offset, Length, 'pansichar') then Exit(PointerTo(Ord(ttChar), Node));
  if WordIs(Offset, Length, 'pchar') then Exit(PointerTo(Ord(ttChar), Node));
  if WordIs(Offset, Length, 'shortstring') then Exit(ShortStringDesc(Node));
  Index := FindUserType(Offset, Length);
  if Index < 0 then
  begin
    Fail(ceUnsupported, Node);
    Exit(-1);
  end;
  NamedTypeDesc := UserTypes[Index].Desc;
end;

{ пїп╦ я├п╣ я√п╪'я▐ п╡пІп╣ я┴п╬я│я▄ п╬пЇпҐп╟я┤п╟я■ я▐п╨ я┌п╦п©: п╡п╠я┐пЄп╬п╡п╟пҐп╦п╧ я│п╨п╟п╩я▐я─,
  я│я┌п╟пҐпЄп╟я─я┌пҐп╦п╧ п╡п╨п╟пЇя√п╡пҐп╦п╨ FPC я┤п╦ п╡пІп╣ п╬пЁп╬п╩п╬я┬п╣пҐп╦п╧ п╨п╬я─п╦я│я┌я┐п╡п╟я├я▄п╨п╦п╧ я┌п╦п©. }
function IsKnownTypeName(Offset, Length: LongInt): Boolean;
begin
  IsKnownTypeName := True;
  if TypeByName(Offset, Length) <> ttNone then
    Exit;
  if WordIs(Offset, Length, 'pointer') or WordIs(Offset, Length, 'pbyte') or
     WordIs(Offset, Length, 'pword') or WordIs(Offset, Length, 'plongword') or
     WordIs(Offset, Length, 'pdword') or WordIs(Offset, Length, 'pqword') or
     WordIs(Offset, Length, 'plongint') or WordIs(Offset, Length, 'pint64') or
     WordIs(Offset, Length, 'pansichar') or WordIs(Offset, Length, 'pchar') or
     WordIs(Offset, Length, 'shortstring') then
    Exit;
  if FindUserType(Offset, Length) >= 0 then
    Exit;
  IsKnownTypeName := False;
end;

{ п°я√я│я├п╣ пЄп╩я▐ я┌п╦п©я┐, пҐп╟пЇп╡п╟пҐп╬пЁп╬ пЄп╬ п╬пЁп╬п╩п╬я┬п╣пҐпҐя▐. п÷п╬п╡п╣я─я┌п╟я■ я√пҐпЄп╣п╨я│ я┐ Descs,
  я▐п╨п╦п╧ п©я√пЇпҐя√я┬п╣ пЇп╟п©п╬п╡пҐп╦я┌я▄я│я▐ я│п©я─п╟п╡пІпҐя√п╪ п╬п©п╦я│п╬п╪. }
function ForwardTypeDesc(Node: TAstNodeId): LongInt;
var
  Offset, Length, Index, D: LongInt;
begin
  Offset := Tree^.Nodes[Node].StartOffset;
  Length := NodeLength(Node);
  while (Length > 0) and (Text[Offset + Length - 1] <= ' ') do
    Dec(Length);
  Index := FindUserType(Offset, Length);
  if Index >= 0 then
    Exit(UserTypes[Index].Desc);
  if UserTypeCount >= MaxUserTypes then
  begin
    Fail(ceTooLarge, Node);
    Exit(-1);
  end;
  D := NewDesc(dkScalar, Node);
  if D < 0 then
    Exit(-1);
  Descs[D].Size := 0;
  Descs[D].Align := 1;
  UserTypes[UserTypeCount].NameOffset := PtrInt(Text) + Offset;
  UserTypes[UserTypeCount].NameLength := Length;
  UserTypes[UserTypeCount].Module := CompilingModule;
  UserTypes[UserTypeCount].Desc := D;
  UserTypes[UserTypeCount].IsForward := True;
  Inc(UserTypeCount);
  ForwardTypeDesc := D;
end;



function ResolveType(Node: TAstNodeId): LongInt; forward;

function ArrayDesc(Node: TAstNodeId): LongInt;
var
  Bounds: array[0..15] of Int64;
  Child, Last: TAstNodeId;
  Dims, I, Elem, IndexDesc: LongInt;
  Lo, Hi: TExpr;
  D: LongInt;
  Total: Int64;
begin
  ArrayDesc := -1;
  Dims := 0;
  Child := Tree^.Nodes[Node].FirstChild;
  Last := Tree^.Nodes[Node].LastChild;
  if Tree^.Nodes[Node].Value = KISTOCHKA_ARRAY_INDEX_TYPE then
  begin
    { `array[TEnum] of T`: п╬пЄп╦пҐ п╡п╦п╪я√я─, п╟ п╪п╣пІп╟п╪п╦ я■ пЄя√п╟п©п╟пЇп╬пҐ пЇпҐп╟я┤п╣пҐя▄
      п©п╣я─п╣п╩я√п╨я┐ (0..High(TEnum)), я▐п╨ я┐ FPC. п├пҐпЄп╣п╨я│-я┌п╦п© п╪я┐я│п╦я┌я▄ п╠я┐я┌п╦
      п©п╣я─п╣п╩я√п╨п╬п╪; Byte, Boolean я┤п╦ Char п╩п╦я┬п╟я▌я┌я▄я│я▐ п╡я√пЄп╪п╬п╡п╬я▌, п╠п╬ я≈я┘пҐя▐
      п╪я√я│я┌п╨я√я│я┌я▄ пҐп╣ п╡п╦п╡п╬пЄп╦я┌я▄я│я▐ пЇ п╬пЁп╬п╩п╬я┬п╣пҐпҐя▐ я┌п╦п©я┐. }
    if (Child < 0) or (Child = Last) or
       (Tree^.Nodes[Child].NextSibling <> Last) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    IndexDesc := NamedTypeDesc(Child);
    if IndexDesc < 0 then
      Exit;
    if Descs[IndexDesc].Kind <> dkEnum then
    begin
      Fail(ceUnsupported, Child);
      Exit;
    end;
    Elem := ResolveType(Last);
    if Elem < 0 then
      Exit;
    Total := (Int64(Descs[IndexDesc].Hi) - Descs[IndexDesc].Lo + 1) *
      Descs[Elem].Size;
    if Total > MaxStaticAggregate then
    begin
      Fail(ceTooLarge, Node);
      Exit;
    end;
    D := NewDesc(dkArray, Node);
    if D < 0 then
      Exit;
    Descs[D].Lo := Descs[IndexDesc].Lo;
    Descs[D].Hi := Descs[IndexDesc].Hi;
    Descs[D].Elem := Elem;
    Descs[D].Size := LongInt(Total);
    Descs[D].Align := Descs[Elem].Align;
    ArrayDesc := D;
    Exit;
  end;
  while (Child >= 0) and (Child <> Last) do
  begin
    if Dims >= 8 then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    Lo := ConstExprOf(ecS, 0);
    Hi := Lo;
    if (not TryConst(Child, Lo)) or (Lo.Cls <> ecS) then
    begin
      Fail(ceUnsupported, Child);
      Exit;
    end;
    Child := Tree^.Nodes[Child].NextSibling;
    if (Child < 0) or (Child = Last) or (not TryConst(Child, Hi)) or
       (Hi.Cls <> ecS) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    if (Lo.Value > Hi.Value) or (Lo.Value < -2147483648) or
       (Hi.Value > 2147483647) then
    begin
      Fail(ceNumberRange, Child);
      Exit;
    end;
    Bounds[2 * Dims] := Lo.Value;
    Bounds[2 * Dims + 1] := Hi.Value;
    Inc(Dims);
    Child := Tree^.Nodes[Child].NextSibling;
  end;
  if Dims = 0 then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  Elem := ResolveType(Last);
  if Elem < 0 then
    Exit;
  for I := Dims - 1 downto 0 do
  begin
    Total := (Bounds[2 * I + 1] - Bounds[2 * I] + 1) * Descs[Elem].Size;
    if Total > MaxStaticAggregate then
    begin
      Fail(ceTooLarge, Node);
      Exit;
    end;
    D := NewDesc(dkArray, Node);
    if D < 0 then
      Exit;
    Descs[D].Lo := Bounds[2 * I];
    Descs[D].Hi := Bounds[2 * I + 1];
    Descs[D].Elem := Elem;
    Descs[D].Size := LongInt(Total);
    Descs[D].Align := Descs[Elem].Align;
    Elem := D;
  end;
  ArrayDesc := Elem;
end;

function RecordDesc(Node: TAstNodeId): LongInt;
var
  Declaration, TypeNode, Name: TAstNodeId;
  FieldDesc, D, Offset, MaxAlign, I, First: LongInt;
  NameOffset, NameLength: LongInt;
begin
  RecordDesc := -1;
  D := NewDesc(dkRecord, Node);
  if D < 0 then
    Exit;
  First := FieldCount;
  Offset := 0;
  MaxAlign := 1;
  Declaration := Tree^.Nodes[Node].FirstChild;
  while (Declaration >= 0) and (Failure = ceNone) do
  begin
    if Tree^.Nodes[Declaration].Kind <> akVariableDeclaration then
    begin
      Fail(ceUnsupported, Declaration);
      Exit;
    end;
    if Tree^.Nodes[Declaration].Value = KISTOCHKA_VAR_EXPORT then
    begin
      Fail(ceUnsupported, Declaration);   { export name: я│п╦п╪п╡п╬п╩ пЄп╩я▐ п╩я√пҐп╨п╣я─п╟ }
      Exit;
    end;
    TypeNode := Tree^.Nodes[Declaration].LastChild;
    FieldDesc := ResolveType(TypeNode);
    if FieldDesc < 0 then
      Exit;
    Name := Tree^.Nodes[Declaration].FirstChild;
    while (Name >= 0) and (Name <> TypeNode) do
    begin
      if (Tree^.Nodes[Name].Kind <> akIdentifier) or
         (FieldCount >= MaxFields) then
      begin
        Fail(ceUnsupported, Name);
        Exit;
      end;
      NameSpan(Name, NameOffset, NameLength);
      for I := First to FieldCount - 1 do
        if SameName(Fields[I].NameOffset, Fields[I].NameLength, NameOffset,
          NameLength) then
        begin
          Fail(ceDuplicateName, Name);
          Exit;
        end;
      Offset := AlignUp(Offset, Descs[FieldDesc].Align);
      Fields[FieldCount].NameOffset := PtrInt(Text) + NameOffset;
      Fields[FieldCount].NameLength := NameLength;
      Fields[FieldCount].Offset := Offset;
      Fields[FieldCount].Desc := FieldDesc;
      Inc(FieldCount);
      Offset := Offset + Descs[FieldDesc].Size;
      if Descs[FieldDesc].Align > MaxAlign then
        MaxAlign := Descs[FieldDesc].Align;
      Name := Tree^.Nodes[Name].NextSibling;
    end;
    Declaration := Tree^.Nodes[Declaration].NextSibling;
  end;
  if (FieldCount = First) or (Offset > MaxAggregate) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  Descs[D].FirstField := First;
  Descs[D].FieldCount := FieldCount - First;
  Descs[D].Align := MaxAlign;
  Descs[D].Size := AlignUp(Offset, MaxAlign);
  RecordDesc := D;
end;

{ `array of T` я┐ я│п©п╦я│п╨я┐ п©п╟я─п╟п╪п╣я┌я─я√п╡: п╡п╨п╟пЇя√п╡пҐп╦п╨ пҐп╟ п╣п╩п╣п╪п╣пҐя┌. п■п╬п╡пІп╦пҐя┐
  п©п╣я─п╣пЄп╟я■п╪п╬ п╬п╨я─п╣п╪п╦п╪ п©я─п╦я┘п╬п╡п╟пҐп╦п╪ я│п╩п╬я┌п╬п╪, я┌п╬пІ пЄп╣я│п╨я─п╦п©я┌п╬я─ - пЇп╡п╦я┤п╟п╧пҐп╦п╧
  п╡п╨п╟пЇя√п╡пҐп╦п╨ я√пЇ я├я√п╩п╩я▌, п╟ IsOpenArrayDesc п╨п╟пІп╣, я┴п╬ п╡п╦п╨п╩п╦п╨ п╪я┐я│п╦я┌я▄ пЄп╬пЄп╟я┌п╦
  я┴п╣ п╧ пЄп╬п╡пІп╦пҐя┐. }
function OpenArrayDesc(Node: TAstNodeId): LongInt;
var
  Elem, D: LongInt;
begin
  OpenArrayDesc := -1;
  Elem := ResolveType(Tree^.Nodes[Node].FirstChild);
  if Elem < 0 then
    Exit;
  D := NewDesc(dkPointer, Node);
  if D < 0 then
    Exit;
  Descs[D].Size := 8;
  Descs[D].Align := 8;
  Descs[D].Target := Elem;
  IsOpenArrayDesc[D] := True;
  OpenArrayDesc := D;
end;

function EnumerationDesc(Node: TAstNodeId): LongInt;
var
  Child, Count, D: LongInt;
  Scalar: TTypeId;
begin
  Count := 0;
  Child := Tree^.Nodes[Node].FirstChild;
  while (Child >= 0) and (Failure = ceNone) do
  begin
    if Tree^.Nodes[Child].Kind <> akIdentifier then
    begin
      Fail(ceUnsupported, Child);
      Exit(-1);
    end;
    Inc(Count);
    Child := Tree^.Nodes[Child].NextSibling;
  end;
  if (Count = 0) or (Count > 32768) then
  begin
    Fail(ceTooLarge, Node);
    Exit(-1);
  end;
  { п▒п╣пЇ п╨п╬п╪п©п╟п╨я┌пҐп╬пЁп╬ я─п╣пІп╦п╪я┐ FPC пЇп╠п╣я─я√пЁп╟я■ п©п╣я─п╣п╩я√п╨ я┐ я┤п╬я┌п╦я─я▄п╬я┘ п╠п╟п╧я┌п╟я┘. }
  if Tree^.Nodes[Node].Value = 0 then
    Scalar := ttLongWord
  else if Count <= 256 then
    Scalar := ttByte
  else if Count <= 65536 then
    Scalar := ttWord
  else
    Scalar := ttLongWord;
  D := NewDesc(dkEnum, Node);
  if D < 0 then
    Exit(-1);
  Descs[D].Scalar := Scalar;
  Descs[D].Size := TypeSize(Scalar);
  Descs[D].Align := Descs[D].Size;
  Descs[D].Lo := 0;
  Descs[D].Hi := Count - 1;
  Result := D;
end;

{ type T = function(a: A; var b: B): R; / procedure(...): п╡п╨п╟пЇя√п╡пҐп╦п╨ я√пЇ я│п╦пЁпҐп╟я┌я┐я─п╬я▌. }
function ProceduralDesc(Node: TAstNodeId): LongInt;
var
  Child, TypeNode, Part: TAstNodeId;
  D, Operation, Count: LongInt;
  Sig: LongInt;
begin
  ProceduralDesc := -1;
  if SigCount >= MaxSigs then
  begin
    Fail(ceTooLarge, Node);
    Exit;
  end;
  Sig := SigCount;
  Inc(SigCount);
  FillChar(SigRoutines[Sig], SizeOf(TRoutine), 0);
  SigRoutines[Sig].Position := -1;
  Child := Tree^.Nodes[Node].FirstChild;
  while (Child >= 0) and (Tree^.Nodes[Child].Kind = akParameter) do
  begin
    if Tree^.Nodes[Child].Value = KISTOCHKA_PARAM_UNTYPED then
    begin
      Fail(ceUnsupported, Child);
      Exit;
    end;
    Operation := Tree^.Nodes[Child].OperatorCode;
    if Operation = Ord(tkOut) then
      Operation := Ord(tkVar);
    TypeNode := Tree^.Nodes[Child].LastChild;
    D := ResolveType(TypeNode);
    if (D < 0) or
       ((Operation <> Ord(tkIdentifier)) and (Operation <> Ord(tkConst)) and
        (Operation <> Ord(tkVar))) or
       ((Descs[D].Kind in [dkArray, dkRecord]) and (Operation <> Ord(tkVar))) then
    begin
      Fail(ceUnsupported, Child);
      Exit;
    end;
    Part := Tree^.Nodes[Child].FirstChild;
    while (Part >= 0) and (Part <> TypeNode) do
    begin
      Count := SigRoutines[Sig].ParameterCount;
      if Count >= KISTOCHKA_MAX_PARAMETERS then
      begin
        Fail(ceTooLarge, Part);
        Exit;
      end;
      SigRoutines[Sig].ByReference[Count] := Operation = Ord(tkVar);
      SigRoutines[Sig].ParameterDesc[Count] := D;
      Inc(SigRoutines[Sig].ParameterCount);
      Part := Tree^.Nodes[Part].NextSibling;
    end;
    Child := Tree^.Nodes[Child].NextSibling;
  end;
  { п▓я√пЄп╨я─п╦я┌я√ п╪п╟я│п╦п╡п╦ п╡ п©я─п╬я├п╣пЄя┐я─пҐп╬п╪я┐ я┌п╦п©я√ п©п╬п╨п╦ пҐп╣ п©я√пЄя┌я─п╦п╪я┐я■п╪п╬, я┌п╬пІ
    п©я─п╦я┘п╬п╡п╟пҐп╦я┘ пЄп╬п╡пІп╦пҐ пҐп╣п╪п╟я■: п╬пЁп╬п╩п╬я┬п╣пҐп╦я┘ я√ я└п╟п╨я┌п╦я┤пҐп╦я┘ п©п╟я─п╟п╪п╣я┌я─я√п╡ п©п╬я─я√п╡пҐя┐. }
  SigRoutines[Sig].NamedCount := SigRoutines[Sig].ParameterCount;
  { п╒п╟ я│п╟п╪п╟ п╪п╣пІп╟, я┴п╬ пЄп╩я▐ я─я┐я┌п╦пҐ я√пЇ cdecl: System V п╨п╩п╟пЄп╣ пЄп╬ я┬п╣я│я┌п╦
    я├я√п╩п╦я┘ п╟я─пЁя┐п╪п╣пҐя┌я√п╡ я┐ я─п╣пЁя√я│я┌я─п╦, я√ п я√я│я┌п╬я┤п╨п╟ пЄп╩я▐ я│п╨п╟п╩я▐я─я√п╡ п©п╣я─п╣пЄп╟я■ я≈я┘
    я┌п╟п╨ я│п╟п╪п╬. п≈п╟п©п╦я│п╦ п╧ п╪п╟я│п╦п╡п╦ я┌я┐я┌ п╡я√пЄя┘п╦п╩п╣пҐя√ п╡п╦я┴п╣, я─п╣пЇя┐п╩я▄я┌п╟я┌-пЇп╟п©п╦я│ -
    пҐп╦пІя┤п╣, я┌п╬пІ п╩п╦я┬п╟я■я┌я▄я│я▐ п©п╬я─п╟я┘я┐п╡п╟я┌п╦ п©п╟я─п╟п╪п╣я┌я─п╦. }
  if (Tree^.Nodes[Node].Value and KISTOCHKA_ROUTINE_CDECL) <> 0 then
  begin
    if SigRoutines[Sig].ParameterCount > KISTOCHKA_CDECL_MAX_REGISTERS then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
  end;
  if Child >= 0 then
  begin
    D := ResolveType(Child);
    if (D < 0) or (Descs[D].Kind in [dkArray, dkRecord]) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    SigRoutines[Sig].IsFunction := True;
    SigRoutines[Sig].ResultType := StoreType(D);
    SigRoutines[Sig].ResultDesc := D;
  end;
  D := NewDesc(dkPointer, Node);
  if D < 0 then
    Exit;
  Descs[D].Size := 8;
  Descs[D].Align := 8;
  Descs[D].Sig := Sig;
  ProceduralDesc := D;
end;

function ResolveType(Node: TAstNodeId): LongInt;
var
  Target: LongInt;
begin
  ResolveType := -1;
  if (Node < 0) or (Failure <> ceNone) then
    Exit;
  case Tree^.Nodes[Node].Kind of
    akNamedType:
      ResolveType := NamedTypeDesc(Node);
    akArrayType:
      if Tree^.Nodes[Node].Value = KISTOCHKA_ARRAY_OPEN then
      begin
        Fail(ceUnsupported, Node);          { п╡я√пЄп╨я─п╦я┌п╦п╧ п╪п╟я│п╦п╡ }
        ResolveType := -1;
      end
      else
        ResolveType := ArrayDesc(Node);
    akRecordType:
      ResolveType := RecordDesc(Node);
    akEnumerationType:
      ResolveType := EnumerationDesc(Node);
    akSetType:
      begin
        { п°пҐп╬пІп╦пҐп╟ - п╠я√я┌п╬п╡п╟ п╪п╟я│п╨п╟ пҐп╟ 32 п╣п╩п╣п╪п╣пҐя┌п╦, я┌п╬п╠я┌п╬ LongWord.
          п▒п╟пЇп╬п╡п╦п╧ я┌п╦п© п╪я┐я│п╦я┌я▄ п╠я┐я┌п╦ п╬пЄпҐп╬я│п╩я√п╡пҐп╦п╪: п©п╣я─п╣п╩я√п╨ пЄп╬ 32 пЇпҐп╟я┤п╣пҐя▄
          п╟п╠п╬ Byte. п╗п╦я─я┬п╦п╧ п╡я√пЄя┘п╦п╩я▐я■п╪п╬: п╪п╟я│п╨п╟ п╧п╬пЁп╬ пҐп╣ п╡п╪я√я│я┌п╦я┌я▄, п╟
          п╪п╬п╡я┤п╨п╦ п╬п╠я─я√пЇп╟я┌п╦ п╠я√я┌п╦ пЁя√я─я┬п╣ пЇп╟ п╡я√пЄп╪п╬п╡я┐. }
        Target := ResolveType(Tree^.Nodes[Node].FirstChild);
        if Target < 0 then
          ResolveType := -1
        else if (Descs[Target].Kind = dkEnum) and (Descs[Target].Hi < 32) then
          ResolveType := SetDesc(Target, Node)
        else if (Descs[Target].Kind = dkScalar) and
                (Descs[Target].Size = 1) then
          ResolveType := SetDesc(Target, Node)
        else
          Fail(ceUnsupported, Node);
      end;
    akProceduralType:
      ResolveType := ProceduralDesc(Node);
    akPointerType:
      begin
        { `PRec = ^TRec` пЄп╬ п╬пЁп╬п╩п╬я┬п╣пҐпҐя▐ TRec: я├я√п╩я▄ я┴п╣ пҐп╣п╡я√пЄп╬п╪п╟, п╟п╩п╣
          п╡п╨п╟пЇя√п╡пҐп╦п╨ п╪п╟я■ я│я┌п╟п╩п╦п╧ я─п╬пЇп╪я√я─, я┌п╬пІ п╪я√я│я├п╣ п©я√пЄ я┌п╦п© п╡п╦пЄя√п╩я▐я■п╪п╬
          пЇп╟я─п╟пЇ, п╟ п╡п╪я√я│я┌ пЄп╬п©п╦я┬п╣я┌я▄я│я▐ п©я─п╦ п╬пЁп╬п╩п╬я┬п╣пҐпҐя√. }
        if (Tree^.Nodes[Node].FirstChild >= 0) and
           (Tree^.Nodes[Tree^.Nodes[Node].FirstChild].Kind = akNamedType) and
           not IsKnownTypeName(Tree^.Nodes[Tree^.Nodes[Node].FirstChild].StartOffset,
             NodeLength(Tree^.Nodes[Node].FirstChild)) then
          ResolveType := PointerTo(ForwardTypeDesc(Tree^.Nodes[Node].FirstChild), Node)
        else
        begin
          Target := ResolveType(Tree^.Nodes[Node].FirstChild);
          if Target >= 0 then
            ResolveType := PointerTo(Target, Node);
        end;
      end;
  else
    Fail(ceUnsupported, Node);
  end;
end;

procedure CheckClass(Node: TAstNodeId; const E: TExpr; Wanted: TClass);
begin
  if E.Cls <> Wanted then
    Fail(ceTypeMismatch, Node);
end;

{ ---------- п╟пЄя─п╣я│п╦: я√пҐпЄп╣п╨я│п╦, п©п╬п╩я▐, п╡п╨п╟пЇя√п╡пҐп╦п╨п╦ ---------- }

function NextOf(Node: TAstNodeId): TAstNodeId;
begin
  NextOf := Tree^.Nodes[Node].NextSibling;
end;

function IsDesignatorNode(Node: TAstNodeId): Boolean;
var
  Symbol: TSymbol;
begin
  IsDesignatorNode := False;
  case Tree^.Nodes[Node].Kind of
    akIdentifier:
      IsDesignatorNode := FindSymbol(Node, Symbol) and not Symbol.IsConst;
    akFieldExpression, akIndexExpression, akDereferenceExpression:
      IsDesignatorNode := True;
  end;
end;

{ п░пЄя─п╣я│п╟ п╡ rax пЇя│я┐п╡п╟я■я┌я▄я│я▐ пҐп╟ п©п╬п╩п╣ пЇп╟п©п╦я│я┐. }
procedure StepField(var D: LongInt; FieldNode: TAstNodeId);
var
  I, Offset, Length: LongInt;
begin
  if (D < 0) or (Descs[D].Kind <> dkRecord) then
  begin
    Fail(ceTypeMismatch, FieldNode);
    D := -1;
    Exit;
  end;
  NameSpan(FieldNode, Offset, Length);
  for I := Descs[D].FirstField to Descs[D].FirstField + Descs[D].FieldCount - 1 do
    if SameName(Fields[I].NameOffset, Fields[I].NameLength, Offset, Length) then
    begin
      if Fields[I].Offset > 0 then
      begin
        Emit2($48, $05);                 { add rax, imm32 }
        EmitNumber(Fields[I].Offset, 4);
      end;
      D := Fields[I].Desc;
      Exit;
    end;
  Fail(ceUnknownName, FieldNode);
  D := -1;
end;

{ п░пЄя─п╣я│п╟ п╡ rax пЇя│я┐п╡п╟я■я┌я▄я│я▐ пҐп╟ п╣п╩п╣п╪п╣пҐя┌ п╪п╟я│п╦п╡я┐; п╪п╣пІя√ пҐп╣ п©п╣я─п╣п╡я√я─я▐я▌я┌я▄я│я▐, я▐п╨ я┐ FPC
  п╠п╣пЇ {$R+}. }
procedure StepIndex(var D: LongInt; IndexNode: TAstNodeId);
var
  E: TExpr;
  PointerIndex: Boolean;
  Elem: LongInt;
  Lo: Int64;
begin
  PointerIndex := IsPointerDesc(D) and (Descs[D].Target >= 0);
  if (D < 0) or ((Descs[D].Kind <> dkArray) and not PointerIndex) then
  begin
    Fail(ceTypeMismatch, IndexNode);
    D := -1;
    Exit;
  end;
  if PointerIndex then
  begin
    { P[i]: пЇпҐп╟я┤п╣пҐпҐя▐ п╡п╨п╟пЇя√п╡пҐп╦п╨п╟ - п©п╬я┤п╟я┌п╬п╨ "п╪п╟я│п╦п╡я┐" пЇ пҐп╦пІпҐя▄п╬я▌ п╪п╣пІп╣я▌ 0. }
    Emit3($48, $8B, $00);                { mov rax, [rax] }
    Elem := Descs[D].Target;
    Lo := 0;
  end
  else
  begin
    Elem := Descs[D].Elem;
    Lo := Descs[D].Lo;
  end;
  Emit($50);                             { push rax: п©п╬я┤п╟я┌п╬п╨ п╪п╟я│п╦п╡я┐ }
  E := Expression(IndexNode);
  if Failure <> ceNone then
    Exit;
  { п├пҐпЄп╣п╨я│ п╪п╬пІп╣ п╠я┐я┌п╦ п╧ п╠п╣пЇпЇпҐп╟п╨п╬п╡п╦п╪: я▐пЄя─п╬ я√пҐпЄп╣п╨я│я┐я■ п╪п╟я│п╦п╡п╦ я┤п╣я─п╣пЇ
    PtrUInt (wsm.kheap: BlockMap[ByteIndex]). FPC я├п╣ пЄп╬пЇп╡п╬п╩я▐я■. }
  if (E.Cls <> ecS) and (E.Cls <> ecU) then
  begin
    Fail(ceTypeMismatch, IndexNode);
    Exit;
  end;
  LoadImmediate(2, Lo);                  { mov rdx, пҐп╦пІпҐя▐ п╪п╣пІп╟ }
  Emit3($48, $29, $D0);                  { sub rax, rdx }
  LoadImmediate(2, Descs[Elem].Size);
  Emit4($48, $0F, $AF, $C2);             { imul rax, rdx }
  Emit($59);                             { pop rcx }
  Emit3($48, $01, $C8);                  { add rax, rcx }
  D := Elem;
end;

procedure StepDeref(var D: LongInt; Node: TAstNodeId);
begin
  if IsPointerDesc(D) and (Descs[D].Target < 0) then
  begin
    Fail(ceTypeMismatch, Node);          { Pointer п╠п╣пЇ я┌п╦п©я┐ пҐп╣ я─п╬пЇя√п╪п╣пҐп╬п╡я┐я■я┌я▄я│я▐ }
    D := -1;
    Exit;
  end;
  if not IsPointerDesc(D) then
  begin
    Fail(ceTypeMismatch, Node);
    D := -1;
    Exit;
  end;
  Emit3($48, $8B, $00);                  { mov rax, [rax] }
  D := Descs[D].Target;
end;

{ п⌡п╦я┬п╟я■ п╡ rax п╟пЄя─п╣я│я┐ п╪я√я│я├я▐; D - п╧п╬пЁп╬ я┌п╦п©, Writable - я┤п╦ п╪п╬пІпҐп╟ п©п╦я│п╟я┌п╦. }
procedure Designator(Node: TAstNodeId; out D: LongInt; out Writable: Boolean);
var
  Symbol: TSymbol;
  Base, Child: TAstNodeId;
  E: TExpr;
begin
  D := -1;
  Writable := False;
  if Failure <> ceNone then
    Exit;
  case Tree^.Nodes[Node].Kind of
    akIdentifier:
      if not FindSymbol(Node, Symbol) then
        Fail(ceUnknownName, Node)
      else if Symbol.IsConst then
        Fail(ceTypeMismatch, Node)
      else
      begin
        EmitAddress(Symbol.Place, Symbol.Displacement, Symbol.Level);
        D := Symbol.Desc;
        Writable := not (Symbol.ReadOnly or
          IsLoopVariable(Symbol.Place, Symbol.Displacement));
      end;

    akFieldExpression:
      if QualifiedGlobal(Node, Symbol) then
      begin
        EmitAddress(Symbol.Place, Symbol.Displacement, Symbol.Level);
        D := Symbol.Desc;
        Writable := not (Symbol.ReadOnly or
          IsLoopVariable(Symbol.Place, Symbol.Displacement));
      end
      else
      begin
        Designator(Tree^.Nodes[Node].FirstChild, D, Writable);
        if Failure = ceNone then
          StepField(D, Tree^.Nodes[Node].LastChild);
      end;

    akIndexExpression:
      begin
        Base := Tree^.Nodes[Node].FirstChild;
        Designator(Base, D, Writable);
        Child := NextOf(Base);
        while (Child >= 0) and (Failure = ceNone) do
        begin
          if IsPointerDesc(D) then
            Writable := True;            { P[i] п©п╦я┬п╣ я┐ п╡п╨п╟пЇп╟пҐя┐ п©п╟п╪'я▐я┌я▄ }
          StepIndex(D, Child);
          Child := NextOf(Child);
        end;
      end;

    akDereferenceExpression:
      begin
        Base := Tree^.Nodes[Node].FirstChild;
        if IsDesignatorNode(Base) then
        begin
          Designator(Base, D, Writable);
          if Failure = ceNone then
            StepDeref(D, Node);
        end
        else
        begin
          E := Expression(Base);
          if (Failure = ceNone) and ((E.Cls <> ecP) or (E.Desc < 0)) then
            Fail(ceTypeMismatch, Node)
          else if Failure = ceNone then
            D := Descs[E.Desc].Target;
        end;
        Writable := True;
      end;
  else
    Fail(ceUnsupported, Node);
  end;
end;

{ п÷я─п╬я┤п╦я┌п╟я┌п╦ пЇпҐп╟я┤п╣пҐпҐя▐ пЇп╟ п╟пЄя─п╣я│п╬я▌ п╡ rax. }
function LoadValue(D: LongInt; Node: TAstNodeId): TExpr;
begin
  Result := ConstExprOf(ecS, 0);
  Result.IsConst := False;
  if Failure <> ceNone then
    Exit;
  if (D < 0) or not ((Descs[D].Kind in [dkScalar, dkEnum, dkSet]) or
    IsPointerDesc(D)) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  EmitLoadAtRax(StoreType(D));
  Result := ExprOfDesc(D);
end;

{ пёп╪п╬п╡п╟: п╡п╦я─п╟пЇ Boolean. }
procedure Condition(Node: TAstNodeId);
var
  E: TExpr;
begin
  E := Expression(Node);
  CheckClass(Node, E, ecB);
end;

{ п≈пҐп╟я┤п╣пҐпҐя▐ п╡п╦я─п╟пЇя┐ пЄп╩я▐ пЇп╪я√пҐпҐп╬я≈ я┌п╦п©я┐ D; п╡п╬пҐп╬ п╩п╦я┬п╟я■я┌я▄я│я▐ п╡ rax. }
{ п■п╬пЄп╟я┌п╦ п╠п╟п╧я┌п╦ п╡ п©я┐п╩ (пЇ п╨я√пҐя├п╣п╡п╦п╪ пҐя┐п╩п╣п╪); п©п╬п╡п╣я─я┌п╟я■ пЇя│я┐п╡ п╟п╠п╬ -1. }
function PoolBegin: LongInt;
begin
  PoolBegin := PoolLength;
end;

procedure PoolByte(Value: Byte; Node: TAstNodeId);
begin
  if PoolLength >= MaxPoolBytes then
    Fail(ceTooLarge, Node)
  else
  begin
    PoolData[PoolLength] := Value;
    Inc(PoolLength);
  end;
end;

{ п═п╬пЇя√п╠я─п╟я┌п╦ п╩я√я┌п╣я─п╟п╩ 'ab'#10'cd', #$1B я┌п╬я┴п╬ я┐ п©я┐п╩. }
function PoolAddLiteral(Node: TAstNodeId): LongInt;
var
  I, Stop: LongInt;
  Number: LongInt;
  C: Char;
begin
  PoolAddLiteral := PoolBegin;
  I := Tree^.Nodes[Node].StartOffset;
  Stop := Tree^.Nodes[Node].EndOffset;
  while (I < Stop) and (Failure = ceNone) do
  begin
    C := Text[I];
    if C = '''' then
    begin
      Inc(I);
      while I < Stop do
      begin
        if Text[I] = '''' then
        begin
          if (I + 1 < Stop) and (Text[I + 1] = '''') then
          begin
            PoolByte(39, Node);
            Inc(I, 2);
          end
          else
          begin
            Inc(I);
            Break;
          end;
        end
        else
        begin
          PoolByte(Ord(Text[I]), Node);
          Inc(I);
        end;
      end;
    end
    else if C = '#' then
    begin
      Inc(I);
      Number := 0;
      if (I < Stop) and (Text[I] = '$') then
      begin
        Inc(I);
        while (I < Stop) and (Text[I] in ['0'..'9', 'a'..'f', 'A'..'F']) do
        begin
          if Text[I] <= '9' then
            Number := Number * 16 + Ord(Text[I]) - 48
          else
            Number := Number * 16 + (Ord(Text[I]) or 32) - 87;
          Inc(I);
        end;
      end
      else
        while (I < Stop) and (Text[I] in ['0'..'9']) do
        begin
          Number := Number * 10 + Ord(Text[I]) - 48;
          Inc(I);
        end;
      if Number > 255 then
        Fail(ceNumberRange, Node)
      else
        PoolByte(Number, Node);
    end
    else
      Inc(I);                            { п©я─п╬п╠я√п╩ п╪я√пІ я┤п╟я│я┌п╦пҐп╟п╪п╦ }
  end;
  PoolByte(0, Node);
end;

{ п║я┌п╟п╩п╟ ShortString пЄп╩я▐ я─я▐пЄп╨п╬п╡п╬пЁп╬ п╩я√я┌п╣я─п╟п╩п╟: я─я√п╡пҐп╬ я┌п╟ я│п╟п╪п╟ я─п╬пЇп╨п╩п╟пЄп╨п╟, я┴п╬ п╡
  пЇп╪я√пҐпҐп╬я≈ ShortString - 256 п╠п╟п╧я┌я√п╡, [0] пЄп╬п╡пІп╦пҐп╟, [1..255] п╠п╟п╧я┌п╦, я─п╣я┬я┌п╟ пҐя┐п╩я√.
  п⌡я√я┌п╣я─п╟п╩ я│п©п╣я─я┬я┐ п╩я▐пЁп╟я■ п╡ п©я┐п╩ я▐п╨ пЇп╡п╦я┤п╟п╧пҐп╦п╧ я─я▐пЄп╬п╨ (п╠п╟п╧я┌п╦ п©п╩я▌я│ пҐя┐п╩я▄), пЄп╟п╩я√
  п╨п╬п©я√я▌я■я┌я▄я│я▐ п╡ я│я┌п╟п╩я┐: я┌п╟п╨ я─п╬пЇп╠я√я─ п╩я√я┌п╣я─п╟п╩п╟ ('ab'#10'cd', п©п╬пЄп╡п╬я■пҐя√ п╩п╟п©п╨п╦)
  п╩п╦я┬п╟я■я┌я▄я│я▐ п╡ п╬пЄпҐп╬п╪я┐ п╪я√я│я├я√ - я┐ PoolAddLiteral. п÷п╬п╡п╣я─я┌п╟я■ пЇя│я┐п╡ я│я┌п╟п╩п╬я≈ п╡ п©я┐п╩я√
  п╟п╠п╬ -1, я▐п╨я┴п╬ п©я┐п╩ п©п╣я─п╣п©п╬п╡пҐп╦п╡я│я▐ я┤п╦ п╩я√я┌п╣я─п╟п╩ пЄп╬п╡я┬п╦п╧ пЇп╟ 255 п╠п╟п╧я┌я√п╡. }
function PoolAddShortString(Node: TAstNodeId): LongInt;
var
  Start, Off, Len, I: LongInt;
begin
  PoolAddShortString := -1;
  Start := PoolAddLiteral(Node);
  if Failure <> ceNone then
    Exit;
  Len := PoolLength - Start - 1;
  if Len > 255 then
  begin
    Fail(ceTooLarge, Node);
    Exit;
  end;
  Off := PoolBegin;
  PoolByte(Len, Node);                   { [0] пЄп╬п╡пІп╦пҐп╟ }
  for I := 0 to Len - 1 do
    PoolByte(PoolData[Start + I], Node); { [1..Len] п╠п╟п╧я┌п╦ п╩я√я┌п╣я─п╟п╩п╟ }
  for I := Len to 254 do
    PoolByte(0, Node);                   { я─п╣я┬я┌п╟ 256-п╠п╟п╧я┌п╬п╡п╬пЁп╬ п╠п╩п╬п╨п╟ }
  PoolAddShortString := Off;
end;

{ rax := п╟пЄя─п╣я│п╟ я─я▐пЄп╨п╟ пЇ п©я┐п╩я┐. }
procedure LoadPoolAddress(Offset: LongInt; Node: TAstNodeId);
begin
  if PoolFixCount >= MaxPoolFixups then
  begin
    Fail(ceTooLarge, Node);
    Exit;
  end;
  Emit3($48, $8D, $05);                  { lea rax, [rip + disp32] }
  PoolFixPosition[PoolFixCount] := Size;
  PoolFixOffset[PoolFixCount] := Offset;
  Inc(PoolFixCount);
  EmitNumber(0, 4);
end;

{ п я√пҐп╣я├я▄ п╨п╬пЄя┐: пЄп╬п©п╦я│п╟я┌п╦ п©я┐п╩ я√ п╡п╦п©я─п╟п╡п╦я┌п╦ пЇп╡п╣я─пҐп╣пҐпҐя▐. }
procedure FlushPool;
var
  I, Start: LongInt;
begin
  Start := Size;
  for I := 0 to PoolLength - 1 do
    Emit(PoolData[I]);
  for I := 0 to PoolFixCount - 1 do
    Patch(PoolFixPosition[I], Start + PoolFixOffset[I] - (PoolFixPosition[I] + 4));
end;

procedure ExpressionForDesc(Node: TAstNodeId; D: LongInt);
var
  E, Folded: TExpr;
  Offset: LongInt;
begin
  { п║п╦п╪п╡п╬п╩я▄пҐп╟ я│я┌п╟п╩п╟ я┌п╟п╪, пЄп╣ я┤п╣п╨п╟я▌я┌я▄ PAnsiChar: #10 - я─я▐пЄп╬п╨ пЇ п╬пЄпҐп╬пЁп╬ пЇпҐп╟п╨п╟. }
  if IsPointerDesc(D) and (Descs[D].Target = Ord(ttChar)) and
     TryConst(Node, Folded) and (Folded.Cls = ecC) then
  begin
    Offset := PoolBegin;
    PoolByte(Byte(Folded.Value), Node);
    PoolByte(0, Node);
    if Failure = ceNone then
      LoadPoolAddress(Offset, Node);
    Exit;
  end;
  E := Expression(Node);
  if Failure <> ceNone then
    Exit;
  if not AssignableDesc(D, E) then
  begin
    if E.IsConst and (E.Cls = ecS) and IsInteger(ScalarOf(D)) then
      Fail(ceNumberRange, Node)
    else
      Fail(ceTypeMismatch, Node);
  end;
end;

procedure ExpressionFor(Node: TAstNodeId; T: TTypeId);
begin
  ExpressionForDesc(Node, Ord(T));
end;

{ п░я─пЁя┐п╪п╣пҐя┌ пЇп╟ п©п╬я│п╦п╩п╟пҐпҐя▐п╪: пЄп╩я▐ var - п╪я√я│я├п╣ (пЇп╪я√пҐпҐп╟, п╣п╩п╣п╪п╣пҐя┌, п©п╬п╩п╣) я┌п╬пЁп╬ пІ
  я┌п╦п©я┐, п╠п╣пЇ пЄя┐пІп╬п╨; пЄп╩я▐ const пЄп╬пЄп╟я┌п╨п╬п╡п╬ п©я─п╦п╧п╪п╟я■я┌я▄я│я▐ я─я▐пЄп╨п╬п╡п╦п╧ п╩я√я┌п╣я─п╟п╩, я▐п╨я┴п╬
  п©п╟я─п╟п╪п╣я┌я─ - ShortString. }
procedure ReferenceArgument(Node: TAstNodeId; D: LongInt;
  AllowReadOnly: Boolean);
var
  ArgDesc: LongInt;
  Writable: Boolean;
  Offset: LongInt;
begin
  while Tree^.Nodes[Node].Kind = akExpression do
    Node := Tree^.Nodes[Node].LastChild;
  { п⌡я√я┌п╣я─п╟п╩ я▐п╨ п╟я─пЁя┐п╪п╣пҐя┌ `const ShortString`: я┐ п©я┐п╩ п╨п╩п╟пЄп╣я┌я▄я│я▐ я│я┌п╟п╩п╟ я┌я√я■я≈ я│п╟п╪п╬я≈
    я─п╬пЇп╨п╩п╟пЄп╨п╦, я┴п╬ пЇп╪я√пҐпҐп╟ ShortString, я√ п╡ rax п╩я▐пЁп╟я■ я≈я≈ п╟пЄя─п╣я│п╟. FPC я┌п╟п╨п╦п╧
    п╡п╦п╨п╩п╦п╨ п©я─п╦п╧п╪п╟я■; я┐ `var` я┌п╟ `out` - пҐя√, я┌п╬п╪я┐ я┐п╪п╬п╡п╟ - я│п╟п╪п╣ AllowReadOnly. }
  if AllowReadOnly and Descs[D].ShortStr and
     (Tree^.Nodes[Node].Kind = akStringLiteral) then
  begin
    Offset := PoolAddShortString(Node);
    if Failure = ceNone then
      LoadPoolAddress(Offset, Node);
    Exit;
  end;
  if ((Tree^.Nodes[Node].Kind = akIdentifier) and
      (Text[Tree^.Nodes[Node].StartOffset] = '(')) or
     not IsDesignatorNode(Node) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  Designator(Node, ArgDesc, Writable);
  { const-п©п╟я─п╟п╪п╣я┌я─ п╪п╬пІпҐп╟ п©п╣я─п╣пЄп╟я┌п╦ пЄп╟п╩я√ п╡ const: я┤п╦я┌п╟я┌п╦ пЄп╬пЇп╡п╬п╩п╣пҐп╬.
    пё var - пҐя√, я√пҐп╟п╨я┬п╣ я│я┌п╟п╩я┐ п©п╣я─п╣пЄп╟п╩п╦ п╠ я┌я┐пЄп╦, пЄп╣ я≈я≈ пЇп╪я√пҐя▐я┌я▄. }
  if (Failure = ceNone) and
     ((ArgDesc <> D) or ((not Writable) and not AllowReadOnly)) then
    Fail(ceTypeMismatch, Node);
end;

{ п≈п╡п╣я│я┌п╦ rax пЄп╬ я─п╬пЇя─я▐пЄпҐп╬я│я┌я√ я┌п╦п©я┐ T (я─п╣пЇя┐п╩я▄я┌п╟я┌ п╟я│п╣п╪п╠п╩п╣я─п╟ п╪п╟я■ я│п╪я√я┌я┌я▐ п╡пЁп╬я─я√). }
procedure ExtendRaxTo(T: TTypeId);
begin
  case T of
    ttByte, ttChar, ttBoolean: Emit3($0F, $B6, $C0);   { movzx eax, al }
    ttWord: Emit3($0F, $B7, $C0);                      { movzx eax, ax }
    ttLongWord: Emit2($89, $C0);                       { mov eax, eax }
    ttShortInt: Emit4($48, $0F, $BE, $C0);             { movsx rax, al }
    ttSmallInt: Emit4($48, $0F, $BF, $C0);             { movsx rax, ax }
    ttLongInt: Emit3($48, $63, $C0);                   { movsxd rax, eax }
  end;
end;

{ п≈пҐя▐я┌п╦ пЇя√ я│я┌п╣п╨п╟ п╟я─пЁя┐п╪п╣пҐя┌ Index я┐ я─п╣пЁя√я│я┌я─ System V. }
procedure EmitPopArgument(Index: LongInt);
begin
  case Index of
    0: Emit($5F);                        { pop rdi }
    1: Emit($5E);                        { pop rsi }
    2: Emit($5A);                        { pop rdx }
    3: Emit($59);                        { pop rcx }
    4: Emit2($41, $58);                  { pop r8 }
  else
    Emit2($41, $59);                     { pop r9 }
  end;
end;

{ пїп╦ Target - я│п╟п╪п╟ п©я√пЄп©я─п╬пЁя─п╟п╪п╟ Start п╟п╠п╬ я≈я≈ п©я─п╣пЄп╬п╨. }
function IsAncestor(Start, Target: LongInt): Boolean;
var
  R: LongInt;
begin
  R := Start;
  while R >= 0 do
  begin
    if R = Target then
      Exit(True);
    R := Routines[R].ParentRoutine;
  end;
  IsAncestor := False;
end;

{ r10 := я─п╟п╪п╨п╟ п╠п╟я┌я▄п╨п╟ п©я√пЄп©я─п╬пЁя─п╟п╪п╦ Callee. п▓п╦п╨п╩п╦п╨ я√пЇ я│п╟п╪п╬я≈ п╬п╠п╡я√пЄпҐп╬я≈
  п©я√пЄп©я─п╬пЁя─п╟п╪п╦ - я├п╣ rbp; я√пЇ я│я┐я│я√пЄпҐя▄п╬я≈ п╡п╨п╩п╟пЄп╣пҐп╬я≈ - я≈я≈ п╡п╩п╟я│пҐп╟ п╩п╟пҐп╨п╟, пЄп╟п╩я√
  п╩п╟пҐя├я▌пЁп╬п╪ я┐пЁп╬я─я┐. }
procedure EmitStaticLink(Callee: LongInt);
var
  Target, Cur: LongInt;
begin
  Target := Routines[Callee].ParentRoutine;
  Cur := Current;
  if Cur = Target then
  begin
    Emit3($49, $89, $EA);                { mov r10, rbp }
    Exit;
  end;
  Emit3($4C, $8B, $95);                  { mov r10, [rbp+d32] }
  EmitNumber(LongWord(Routines[Cur].StaticLinkSlot), 4);
  Cur := Routines[Cur].ParentRoutine;
  while (Cur >= 0) and (Cur <> Target) do
  begin
    Emit3($4D, $8B, $92);                { mov r10, [r10+d32] }
    EmitNumber(LongWord(Routines[Cur].StaticLinkSlot), 4);
    Cur := Routines[Cur].ParentRoutine;
  end;
end;

procedure Invoke(Routine: LongInt; Argument, Node: TAstNodeId);
var
  Count, I, OpenCount, D: LongInt;
  ArgNode: TAstNodeId;
  OpenLength: array[0..KISTOCHKA_MAX_PARAMETERS - 1] of Int64;
  Writable: Boolean;
  UseVia, Hidden: Boolean;
  Via: TSymbol;
begin
  UseVia := ViaActive;
  Via := ViaSymbol;
  ViaActive := False;
  { п▓п╦п╨п╩п╦п╨п╟я┤ п╪я√пЁ п©п╬п╨п╩п╟я│я┌п╦ п╟пЄя─п╣я│я┐ п©я─п╦пЇпҐп╟я┤п╣пҐпҐя▐ пЄп╩я▐ я─п╣пЇя┐п╩я▄я┌п╟я┌я┐-пЇп╟п©п╦я│я┐ }
  Hidden := ResultDestPending;
  ResultDestPending := False;
  Count := 0;
  OpenCount := 0;
  while (Argument >= 0) and (Failure = ceNone) do
  begin
    if Count >= Routines[Routine].NamedCount then
    begin
      Fail(ceTypeMismatch, Node);
      Exit;
    end;
    if IsOpenArrayDesc[Routines[Routine].ParameterDesc[Count]] then
    begin
      { п▓я√пЄп╨я─п╦я┌п╦п╧ п╪п╟я│п╦п╡: п©п╣я─п╣пЄп╟я■п╪п╬ п╟пЄя─п╣я│я┐ п©п╣я─я┬п╬пЁп╬ п╣п╩п╣п╪п╣пҐя┌п╟, п╟ пЄп╬п╡пІп╦пҐя┐ -
        п╬п╨я─п╣п╪п╦п╪ я│п╩п╬я┌п╬п╪ п©я√я│п╩я▐ п╡я│я√я┘ я√п╪п╣пҐп╬п╡п╟пҐп╦я┘ п╟я─пЁя┐п╪п╣пҐя┌я√п╡. }
      ArgNode := Argument;
      while (ArgNode >= 0) and (Tree^.Nodes[ArgNode].Kind = akExpression) do
        ArgNode := Tree^.Nodes[ArgNode].LastChild;
      Designator(ArgNode, D, Writable);
      if (Failure = ceNone) and (Descs[D].Kind <> dkArray) then
        Fail(ceTypeMismatch, Argument);
      if Failure <> ceNone then
        Exit;
      OpenLength[OpenCount] := Descs[D].Hi - Descs[D].Lo + 1;
      Inc(OpenCount);
    end
    else if Routines[Routine].ByReference[Count] then
      ReferenceArgument(Argument, Routines[Routine].ParameterDesc[Count],
        Routines[Routine].ParamReadOnly[Count])
    else
      ExpressionForDesc(Argument, Routines[Routine].ParameterDesc[Count]);
    Emit($50);                           { push rax }
    Inc(Count);
    Argument := Tree^.Nodes[Argument].NextSibling;
  end;
  if Count <> Routines[Routine].NamedCount then
    Fail(ceTypeMismatch, Node);
  for I := 0 to OpenCount - 1 do
  begin
    LoadImmediate(0, OpenLength[I]);
    Emit($50);                           { push rax: п©я─п╦я┘п╬п╡п╟пҐп╟ пЄп╬п╡пІп╦пҐп╟ }
  end;
  if Routines[Routine].IsAsm then
    for I := Count - 1 downto 0 do
      EmitPopArgument(I);
  { п▓п╨п╩п╟пЄп╣пҐп╟ п©я√пЄп©я─п╬пЁя─п╟п╪п╟ п╠п╟я┤п╦я┌я▄ я─п╟п╪п╨я┐ п╠п╟я┌я▄п╨п╟ я┤п╣я─п╣пЇ я│я┌п╟я┌п╦я┤пҐя┐ п╩п╟пҐп╨я┐ п╡ r10.
    п║я┌п╟п╡п╦п╪п╬ я≈я≈ п╬я│я┌п╟пҐпҐя▄п╬я▌: п╬п╠я┤п╦я│п╩п╣пҐпҐя▐ п╟я─пЁя┐п╪п╣пҐя┌я√п╡ п╪п╬пЁп╩п╦ п╡п╦п╨п╩п╦п╨п╟я┌п╦ я√пҐя┬я√
    п©я√пЄп©я─п╬пЁя─п╟п╪п╦ п╧ п©п╣я─п╣пЇп╟п©п╦я│п╟я┌п╦ r10. п▓п╦п╨п╩п╦п╨ пЇпЇп╬п╡пҐя√ п╩п╣п╨я│п╦я┤пҐп╬я≈ п╬п╠п╩п╟я│я┌я√ -
    п╡я√пЄп╪п╬п╡п╟, п╟ пҐп╣ п╩п╟пҐп╨п╟ п╡ пҐя√п╨я┐пЄп╦. }
  if Routines[Routine].Level > 0 then
  begin
    if not IsAncestor(Current, Routines[Routine].ParentRoutine) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    EmitStaticLink(Routine);
  end;
  if UseVia then
  begin
    EmitLoad(ttInt64, Via.Place, Via.Displacement, Via.Level);
    Emit2($FF, $D0);                     { call rax }
  end
  else
  begin
    Emit($E8);                           { call rel32 }
    EmitCallTarget(Routine);
  end;
  if Routines[Routine].IsAsm then
  begin
    if Routines[Routine].IsFunction then
      ExtendRaxTo(Routines[Routine].ResultType);
  end
  else if (Count > 0) or Hidden then
  begin
    Emit3($48, $81, $C4);                { add rsp, imm32 }
    if Hidden then
      EmitNumber(8 * Count + 8, 4)
    else
      EmitNumber(8 * Count, 4);
  end;
end;

{ п▓п╦п╨п╩п╦п╨ я┤п╣я─п╣пЇ пЇп╪я√пҐпҐя┐ п©я─п╬я├п╣пЄя┐я─пҐп╬пЁп╬ я┌п╦п©я┐: я│п╦пЁпҐп╟я┌я┐я─я┐ п╨п╬п©я√я▌я■п╪п╬ п╡ я┌п╦п╪я┤п╟я│п╬п╡п╦п╧ п╬п©п╦я│,
  я─п╣я┬я┌я┐ я─п╬п╠п╦я┌я▄ Invoke. п÷п╬п╡п╣я─я┌п╟я■ я√пҐпЄп╣п╨я│ п╬п©п╦я│я┐ п╟п╠п╬ -1, я▐п╨я┴п╬ я√п╪'я▐ - пҐп╣ я┌п╟п╨п╟ пЇп╪я√пҐпҐп╟. }
function IndirectRoutine(Name: TAstNodeId): LongInt;
var
  Symbol: TSymbol;
begin
  IndirectRoutine := -1;
  if (Tree^.Nodes[Name].Kind <> akIdentifier) or not FindSymbol(Name, Symbol) or
     Symbol.IsConst or not IsPointerDesc(Symbol.Desc) or
     (Descs[Symbol.Desc].Sig < 0) then
    Exit;
  Routines[KISTOCHKA_MAX_ROUTINES] := SigRoutines[Descs[Symbol.Desc].Sig];
  ViaSymbol := Symbol;
  ViaActive := True;
  IndirectRoutine := KISTOCHKA_MAX_ROUTINES;
end;

{ п÷я√пЄп©я─п╬пЁя─п╟п╪п╟ пЇп╟ я√п╪п╣пҐп╣п╪; п╩п╬п╨п╟п╩я▄пҐп╟ я┤п╦ пЁп╩п╬п╠п╟п╩я▄пҐп╟ пЇп╪я√пҐпҐп╟ я≈я≈ пЇп╟я┌я┐п╩я▐я■. }
function CalledRoutine(Name: TAstNodeId): LongInt;
var
  Offset, Length: LongInt;
  Shadow: TSymbol;
begin
  CalledRoutine := -1;
  NameSpan(Name, Offset, Length);
  if (FindLocal(Offset, Length) < 0) and (FindGlobal(Offset, Length) < 0) and
     not FindOuterSymbol(Name, Offset, Length, Shadow) then
    CalledRoutine := FindRoutine(Offset, Length);
end;

procedure DivideByZeroTrap;
var
  SkipTrap: LongInt;
begin
  Emit3($48, $85, $C9);          { test rcx, rcx }
  SkipTrap := Jump($0F, $85);    { jnz }
  Emit($B8);                     { mov eax, 200 }
  EmitNumber(200, 4);
  EmitExit;
  Land(SkipTrap);
end;

function ComparisonCode(Op: LongInt; Unsigned: Boolean): Byte;
begin
  ComparisonCode := 0;
  if Op = Ord(tkEqual) then ComparisonCode := $94
  else if Op = Ord(tkNotEqual) then ComparisonCode := $95
  else if Unsigned then
  begin
    if Op = Ord(tkLess) then ComparisonCode := $92
    else if Op = Ord(tkLessEqual) then ComparisonCode := $96
    else if Op = Ord(tkGreater) then ComparisonCode := $97
    else if Op = Ord(tkGreaterEqual) then ComparisonCode := $93;
  end
  else
  begin
    if Op = Ord(tkLess) then ComparisonCode := $9C
    else if Op = Ord(tkLessEqual) then ComparisonCode := $9E
    else if Op = Ord(tkGreater) then ComparisonCode := $9F
    else if Op = Ord(tkGreaterEqual) then ComparisonCode := $9D;
  end;
end;

function IsComparison(Op: LongInt): Boolean;
begin
  IsComparison := (Op = Ord(tkEqual)) or (Op = Ord(tkNotEqual)) or
    (Op = Ord(tkLess)) or (Op = Ord(tkLessEqual)) or
    (Op = Ord(tkGreater)) or (Op = Ord(tkGreaterEqual));
end;

{ п≈я│я┐п╡п╦: FPC я─п╟я┘я┐я■ я≈я┘ я┐ я─п╬пЇя─я▐пЄпҐп╬я│я┌я√ я┌п╦п©я┐ п╩я√п╡п╬пЁп╬ п╬п©п╣я─п╟пҐпЄп╟. }
function Shift(Node: TAstNodeId; Op: LongInt): TExpr;
var
  Left, Right: TAstNodeId;
  L, C, R: TExpr;
  Count: LongInt;
  Wide, Variable, Signed: Boolean;
  Bits: LongInt;
begin
  Result := ConstExprOf(ecS, 0);
  Result.IsConst := False;
  Left := Tree^.Nodes[Node].FirstChild;
  Right := Tree^.Nodes[Node].LastChild;
  Variable := not (TryConst(Right, C) and (C.Cls = ecS));
  Count := 0;
  if not Variable then
  begin
    if (C.Value < 0) or (C.Value > 63) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    Count := LongInt(C.Value);
  end;
  L := Expression(Left);
  if Failure <> ceNone then
    Exit;
  if not ClassIsInt(L.Cls) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  { п║я┌п╟п╩п╟ п╠п╣пЇ я┌п╦п©я┐ пҐп╟п╠я┐п╡п╟я■ пҐп╟п╧п╪п╣пҐя┬п╬пЁп╬ я┌п╦п©я┐, я▐п╨ я┐ FPC. }
  if L.IsConst and (L.Bits = 0) then
  begin
    if (L.Value >= 0) and (L.Value <= $7FFFFFFF) then
    begin
      L.TypeId := ttLongInt;
      L.Bits := 32;
    end
    else if (L.Value >= 0) and (L.Value <= $FFFFFFFF) then
    begin
      L.TypeId := ttLongWord;
      L.Bits := 32;
    end
    else
    begin
      L.TypeId := ttInt64;
      L.Bits := 64;
    end;
  end;
  Wide := L.Bits = 64;
  { Byte я√ Word, я▐п╨ я┐ FPC, я─п╬пЇя┬п╦я─я▌я▌я┌я▄я│я▐ пЄп╬ 32 п╠я√я┌ п©п╣я─п╣пЄ пЇя│я┐п╡п╬п╪. п≈пҐп╟п╨п╬п╡я√
    п╡я┐пЇя▄п╨я√ я┌п╦п©п╦ (ShortInt, SmallInt) п©п╬п╨п╦ пҐп╣ п©я√пЄя┌я─п╦п╪я┐я■п╪п╬. }
  if not Wide then
  begin
    if (L.TypeId = ttByte) or (L.TypeId = ttWord) then
    begin
      L.TypeId := ttLongInt;
      L.Bits := 32;
    end
    else if (L.TypeId = ttNone) and (L.Bits <= 32) then
    begin
      { п÷п╬п╠я√я┌п╬п╡п╣ and/or/xor п╡п╩п╟я│пҐп╬пЁп╬ TypeId пҐп╣ п╪п╟я■, п╟п╩п╣ п╨п╩п╟я│ я√ я─п╬пЇя─я▐пЄпҐя√я│я┌я▄
        я┐ пҐя▄п╬пЁп╬ я■: `(Bus and $FF) shl 16` я┐ wsm.pci. FPC п╠п╣я─п╣ я─п╬пЇя─я▐пЄпҐя√я│я┌я▄
        пЇя│я┐п╡я┐ пЇ я┌п╦п©я┐ п╬п©п╣я─п╟пҐпЄп╟ - п╠п╣я─п╣п╪п╬ я≈я≈ пЇ п╨п╩п╟я│я┐ п╡п╦я─п╟пЇя┐ п╧ я─п╬пЇя┬п╦я─я▌я■п╪п╬ пЄп╬
        32 п╠я√я┌ я┌п╟п╨ я│п╟п╪п╬, я▐п╨ Byte я√ Word. }
      if L.Cls = ecU then
        L.TypeId := ttLongWord
      else
        L.TypeId := ttLongInt;
      L.Bits := 32;
    end
    else if not ((L.TypeId = ttLongInt) or (L.TypeId = ttLongWord)) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
  end;
  Bits := L.Bits;
  Signed := (not Wide) and (L.TypeId = ttLongInt);
  if (not Variable) and (Count >= Bits) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  if (not Variable) and (Op = Ord(tkShr)) and Signed and (Count = 0) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  if Variable then
  begin
    Emit($50);                           { push rax: пЇпҐп╟я┤п╣пҐпҐя▐ }
    R := Expression(Right);
    if Failure <> ceNone then
      Exit;
    if not ClassIsInt(R.Cls) then
    begin
      Fail(ceTypeMismatch, Node);
      Exit;
    end;
    Emit2($89, $C1);                     { mov ecx, eax }
    Emit($58);                           { pop rax }
  end;
  Result := L;
  Result.TypeId := ttNone;
  Result.IsConst := False;
  if Op = Ord(tkShl) then
  begin
    if Variable then
    begin
      { п⌡я√я┤п╦п╩я▄пҐп╦п╨ пЇп╡п╬пЄп╦я┌я▄я│я▐ пЇп╟ п╪п╬пЄя┐п╩п╣п╪ я─п╬пЇя─я▐пЄпҐп╬я│я┌я√, я▐п╨ я┐ FPC пҐп╟ x86-64. }
      if Wide then Emit($48);
      Emit2($D3, $E0);                   { shl rax|eax, cl }
    end
    else
    begin
      Emit3($48, $C1, $E0);              { shl rax, imm8 }
      Emit(Byte(Count));
    end;
    if not Wide then
    begin
      if Signed then
        Emit3($48, $63, $C0)             { movsxd rax, eax }
      else
        Emit2($89, $C0);                 { mov eax, eax }
    end;
  end
  else
  begin
    if not Wide then
      Emit2($89, $C0);                   { zero-extend пЄп╬ 32 п╠я√я┌ }
    if Variable then
    begin
      if Wide then Emit($48);
      Emit2($D3, $E8);                   { shr rax|eax, cl }
    end
    else
    begin
      Emit3($48, $C1, $E8);              { shr rax, imm8 }
      Emit(Byte(Count));
    end;
    if not Wide then
    begin
      Result.Cls := ecS;
      Result.Narrow := False;
    end;
  end;
end;

{ X in [a, b, lo..hi]: п╣п╩п╣п╪п╣пҐя┌п╦ - я│я┌п╟п╩я√; п©п╬я─я√п╡пҐя▐пҐпҐя▐ пЇ п╨п╬пІпҐп╦п╪, п©п╣я─п╣я┘я√пЄ пҐп╟ "я┌п╟п╨". }
function InSet(Node: TAstNodeId): TExpr;
const
  MaxHits = 64;
var
  Left, SetNode, Item, LowNode, HighNode: TAstNodeId;
  L, R, Lo, Hi: TExpr;
  Hits: array[0..MaxHits - 1] of LongInt;
  HitCount, Next, Done, I, Skip: LongInt;
begin
  Result := ExprOfType(ttBoolean);
  Left := Tree^.Nodes[Node].FirstChild;
  SetNode := Tree^.Nodes[Node].LastChild;
  L := Expression(Left);
  if Failure <> ceNone then
    Exit;
  if ((L.Cls <> ecS) and (L.Cls <> ecC) and (L.Cls <> ecU)) or (L.Bits = 64) and
     (L.Cls = ecU) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;

  { п°пҐп╬пІп╦пҐп╟-пЇпҐп╟я┤п╣пҐпҐя▐ (пЇп╪я√пҐпҐп╟ я┤п╦ п╡п╦я─п╟пЇ я┌п╦п©я┐ set of T): п©п╣я─п╣п╡я√я─я▐я■п╪п╬ п╠я√я┌ я┐ п╪п╟я│я├я√.
    п≈пҐп╟я┤п╣пҐпҐя▐ X п╡пІп╣ п╡ rax, я┌п╬пІ я┘п╬п╡п╟я■п╪п╬ п╧п╬пЁп╬ пҐп╟ я│я┌п╣п╨я┐, п©п╬п╨п╦ я─п╟я┘я┐я■п╪п╬ п╪п╟я│п╨я┐. }
  if not ((Tree^.Nodes[SetNode].Kind = akExpression) and
     (Tree^.Nodes[SetNode].OperatorCode = Ord(tkLBracket))) then
  begin
    Emit($50);                         { push rax: пЇпҐп╟я┤п╣пҐпҐя▐ X }
    R := Expression(SetNode);
    if Failure <> ceNone then
      Exit;
    if (R.Cls <> ecS) and (R.Cls <> ecU) then
    begin
      Fail(ceTypeMismatch, SetNode);
      Exit;
    end;
    Emit($59);                         { pop rcx: X }
    Emit3($48, $81, $F9);              { cmp rcx, 32 }
    EmitNumber(32, 4);
    Skip := Jump($0F, $83);            { jae: п©п╬пЇп╟ п╪пҐп╬пІп╦пҐп╬я▌ }
    Emit3($48, $D3, $E8);              { shr rax, cl }
    Emit3($83, $E0, $01);              { and eax, 1 }
    Done := Jump($E9, 0);
    Land(Skip);
    Emit2($31, $C0);                   { xor eax, eax }
    Land(Done);
    Exit;
  end;
  HitCount := 0;
  Item := Tree^.Nodes[SetNode].FirstChild;
  while (Item >= 0) and (Failure = ceNone) do
  begin
    if (Tree^.Nodes[Item].Kind = akBinaryExpression) and
       (Tree^.Nodes[Item].OperatorCode = Ord(tkRange)) then
    begin
      LowNode := Tree^.Nodes[Item].FirstChild;
      HighNode := Tree^.Nodes[Item].LastChild;
    end
    else
    begin
      LowNode := Item;
      HighNode := Item;
    end;
    if not (TryConst(LowNode, Lo) and TryConst(HighNode, Hi)) or
       (Lo.Value < 0) or (Hi.Value > $7FFFFFFF) or (Lo.Value > Hi.Value) then
    begin
      Fail(ceUnsupported, Item);
      Exit;
    end;
    if HitCount >= MaxHits then
    begin
      Fail(ceTooLarge, Item);
      Exit;
    end;
    if Lo.Value = Hi.Value then
    begin
      Emit2($48, $3D);                   { cmp rax, imm32 }
      EmitNumber(LongWord(Lo.Value), 4);
      Hits[HitCount] := Jump($0F, $84);  { je }
      Inc(HitCount);
    end
    else
    begin
      Emit2($48, $3D);
      EmitNumber(LongWord(Lo.Value), 4);
      Next := Jump($0F, $8C);            { jl пЄп╟п╩я√ }
      Emit2($48, $3D);
      EmitNumber(LongWord(Hi.Value), 4);
      Hits[HitCount] := Jump($0F, $8E);  { jle я┌п╟п╨ }
      Inc(HitCount);
      Land(Next);
    end;
    Item := Tree^.Nodes[Item].NextSibling;
  end;
  Emit2($31, $C0);                       { xor eax, eax }
  Done := Jump($E9, 0);
  for I := 0 to HitCount - 1 do
    Land(Hits[I]);
  Emit($B8);                             { mov eax, 1 }
  EmitNumber(1, 4);
  Land(Done);
end;

{ п▓я┐пЇп╬п╩ - п╨п╬пҐя│я┌я─я┐п╨я┌п╬я─ п╪пҐп╬пІп╦пҐп╦ [a, b], п╪п╬пІп╩п╦п╡п╬ пЇп╟пЁп╬я─пҐя┐я┌п╦п╧ п╡ п╬п╠пЁп╬я─я┌п╨я┐ п╡п╦я─п╟пЇя┐.

  п║п╟п╪ п╨п╬пҐя│я┌я─я┐п╨я┌п╬я─ - я├п╣ akExpression пЇ OperatorCode = tkLBracket; п╧п╬пЁп╬ пЄя√я┌п╦ -
  п╣п╩п╣п╪п╣пҐя┌п╦, я┌п╬пІ п╬п╠я┘я√пЄ п©п╬ LastChild я√я┬п╬п╡ п©п╬п╡пЇ пҐя▄п╬пЁп╬ пЄп╬ п╬я│я┌п╟пҐпҐя▄п╬пЁп╬ п╣п╩п╣п╪п╣пҐя┌п╟ я√
  пЇп╟п╡пІпЄп╦ п©п╬п╡п╣я─я┌п╟п╡ False. пїп╣я─п╣пЇ я├п╣ пЇпЁп╬я─я┌п╨п╟ TryConst пҐп╣ п╠п╟я┤п╦п╩п╟ п╨п╬пҐя│я┌я─я┐п╨я┌п╬я─п╟ я√
  я─п╟я┘я┐п╡п╟п╩п╟ [kA] + [kB] я▐п╨ 1 + 2: я┌п╦я┘п╬ пҐп╣п©я─п╟п╡п╦п╩я▄пҐп╦п╧ п╬п╠я─п╟пЇ. п├пҐпЄп╣п╨я│п╟я├я√я▐ я│я▌пЄп╦ пҐп╣
  п©п╬я┌я─п╟п©п╩я▐я■ - п╡п╬пҐп╟ п╪п╟я■ п╡п╩п╟я│пҐп╦п╧ п╡п╦пЄ akIndexExpression. }
function IsSetLiteralNode(Node: TAstNodeId): Boolean;
begin
  while (Node >= 0) and (Tree^.Nodes[Node].Kind = akExpression) do
  begin
    if Tree^.Nodes[Node].OperatorCode = Ord(tkLBracket) then
    begin
      IsSetLiteralNode := True;
      Exit;
    end;
    Node := Tree^.Nodes[Node].LastChild;
  end;
  IsSetLiteralNode := (Node >= 0) and (Tree^.Nodes[Node].Kind = akSetLiteral);
end;

{ `'ab' + #10 + 'cd'` - п╨п╬пҐп╨п╟я┌п╣пҐп╟я├я√я▐ я─я▐пЄп╨п╬п╡п╦я┘ я√ я│п╦п╪п╡п╬п╩я▄пҐп╦я┘ п╩я√я┌п╣я─п╟п╩я√п╡.
  п÷я┐п╩ я─я▐пЄп╨я√п╡ я┐пІп╣ я─п╬пЇп╠п╦я─п╟я■ п╡п╣я│я▄ п©я─п╬п╪я√пІп╬п╨ пЄпІп╣я─п╣п╩п╟ (п╩п╟п©п╨п╦, #NN, пЇпҐп╟п╨п╦ + п╪я√пІ
  я┤п╟я│я┌п╦пҐп╟п╪п╦), я┌п╬пІ я┌п╟п╨п╬п╪я┐ п╡я┐пЇп╩я┐ я┌я─п╣п╠п╟ п╩п╦я┬п╣ пҐп╣ пЄп╟я┌п╦ п©я√я┌п╦ п╡ я├я√п╩я┐ п╟я─п╦я└п╪п╣я┌п╦п╨я┐. }
function IsStringPartNode(Node: TAstNodeId): Boolean; forward;

function IsStringConcatNode(Node: TAstNodeId): Boolean;
begin
  while (Node >= 0) and (Tree^.Nodes[Node].Kind = akExpression) do
    Node := Tree^.Nodes[Node].LastChild;
  IsStringConcatNode := (Node >= 0) and
    (Tree^.Nodes[Node].Kind = akBinaryExpression) and
    (Tree^.Nodes[Node].OperatorCode = Ord(tkPlus)) and
    IsStringPartNode(Tree^.Nodes[Node].FirstChild) and
    IsStringPartNode(Tree^.Nodes[Node].LastChild);
end;

function IsStringPartNode(Node: TAstNodeId): Boolean;
begin
  while (Node >= 0) and (Tree^.Nodes[Node].Kind = akExpression) do
    Node := Tree^.Nodes[Node].LastChild;
  if Node < 0 then
    IsStringPartNode := False
  else if (Tree^.Nodes[Node].Kind = akStringLiteral) or
          (Tree^.Nodes[Node].Kind = akCharacterLiteral) then
    IsStringPartNode := True
  else if (Tree^.Nodes[Node].Kind = akBinaryExpression) and
          (Tree^.Nodes[Node].OperatorCode = Ord(tkPlus)) then
    IsStringPartNode :=
      IsStringPartNode(Tree^.Nodes[Node].FirstChild) and
      IsStringPartNode(Tree^.Nodes[Node].LastChild)
  else
    IsStringPartNode := False;
end;

function Binary(Node: TAstNodeId; Op: LongInt): TExpr;
var
  Left, Right: TAstNodeId;
  L, R: TExpr;
  Cls: TClass;
  Skip: LongInt;
  Code: Byte;
  Unsigned: Boolean;
  ElemSize: LongInt;
  PoolOffset: LongInt;
begin
  Result := ConstExprOf(ecS, 0);
  Result.IsConst := False;
  Left := Tree^.Nodes[Node].FirstChild;
  Right := Tree^.Nodes[Node].LastChild;

  { п п╬пҐп╨п╟я┌п╣пҐп╟я├я√я▐ п╩я√я┌п╣я─п╟п╩я√п╡ - я├п╣ я─я▐пЄп╬п╨, п╟ пҐп╣ п╟я─п╦я└п╪п╣я┌п╦п╨п╟: п╟пЄя─п╣я│п╟ пЇ п©я┐п╩я┐. }
  if (Op = Ord(tkPlus)) and IsStringConcatNode(Node) then
  begin
    PoolOffset := PoolAddLiteral(Node);
    if Failure = ceNone then
      LoadPoolAddress(PoolOffset, Node);
    Result := ExprOfDesc(PointerTo(Ord(ttChar), Node));
    Exit;
  end;

  if Op = Ord(tkIn) then
    Exit(InSet(Node));
  if (Op = Ord(tkShl)) or (Op = Ord(tkShr)) then
    Exit(Shift(Node, Op));

  L := Expression(Left);
  if Failure <> ceNone then
    Exit;

  { п⌡п╬пЁя√я┤пҐя√ and/or пҐп╟пЄ Boolean - я√пЇ п╨п╬я─п╬я┌п╨п╦п╪ пЇп╟п╪п╦п╨п╟пҐпҐя▐п╪, я▐п╨ я┐ FPC. }
  if (L.Cls = ecB) and ((Op = Ord(tkAnd)) or (Op = Ord(tkOr))) then
  begin
    if Op = Ord(tkAnd) then
      Skip := JumpIfFalse
    else
      Skip := JumpIfTrue;
    R := Expression(Right);
    CheckClass(Right, R, ecB);
    Land(Skip);
    Result := ExprOfType(ttBoolean);
    Exit;
  end;

  Emit($50);                             { push rax }
  R := Expression(Right);
  if Failure <> ceNone then
    Exit;
  Emit3($48, $89, $C1);                  { mov rcx, rax }
  Emit($58);                             { pop rax }

  if IsSetDesc(L.Desc) or IsSetDesc(R.Desc) or
     IsSetLiteralNode(Left) or IsSetLiteralNode(Right) then
  begin
    { + - * пҐп╟пЄ п╪пҐп╬пІп╦пҐп╟п╪п╦ я┐ FPC - я├п╣ п©п╬п╠я√я┌п╬п╡я√ or / and / and not пҐп╟пЄ п╪п╟я│п╨п╬я▌.
      п·п©п╣я─п╟пҐпЄп╦ п╡пІп╣ п╡ rax я√ rcx. }
    if (Op = Ord(tkPlus)) or (Op = Ord(tkMinus)) or (Op = Ord(tkStar)) then
    begin
      if IsSetDesc(L.Desc) and IsSetDesc(R.Desc) and (L.Desc <> R.Desc) then
      begin
        Fail(ceTypeMismatch, Node);
        Exit;
      end;
      if Op = Ord(tkPlus) then
        Emit3($48, $09, $C8)             { or rax, rcx }
      else if Op = Ord(tkStar) then
        Emit3($48, $21, $C8)             { and rax, rcx }
      else
      begin
        Emit3($48, $F7, $D1);            { not rcx }
        Emit3($48, $21, $C8);            { and rax, rcx }
      end;
      if IsSetDesc(L.Desc) then
        Result := ExprOfDesc(L.Desc)
      else if IsSetDesc(R.Desc) then
        Result := ExprOfDesc(R.Desc)
      else
        Result := ExprOfType(ttLongWord);
      Exit;
    end;
    if not IsComparison(Op) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    if IsSetDesc(L.Desc) and IsSetDesc(R.Desc) and (L.Desc <> R.Desc) then
    begin
      Fail(ceTypeMismatch, Node);
      Exit;
    end;
  end;

  if IsEnumerationDesc(L.Desc) or IsEnumerationDesc(R.Desc) then
  begin
    { п·п©п╣я─п╟пҐпЄ п╠п╣пЇ пЄп╣я│п╨я─п╦п©я┌п╬я─п╟ - я├п╣ я┌п╦п©я√пЇп╬п╡п╟пҐп╟ я│я┌п╟п╩п╟ п©п╣я─п╣п╩я√п╨я┐: я≈я≈
      пЇпҐп╟я┤п╣пҐпҐя▐ я√ я■ п©п╬я─я▐пЄп╨п╬п╡п╦п╪ пҐп╬п╪п╣я─п╬п╪, я┌п╬пІ п╡п╬пҐп╟ я│я┐п╪я√я│пҐп╟ пЇ п╠я┐пЄя▄-я▐п╨п╦п╪
      п©п╣я─п╣п╩я√п╨п╬п╪. п▓п╦п╪п╟пЁп╟я┌п╦ пЇп╠я√пЁя┐ пЄп╣я│п╨я─п╦п©я┌п╬я─я√п╡ п╪п╬пІпҐп╟ п╩п╦я┬п╣ я┌п╬пЄя√, п╨п╬п╩п╦
      п╡я√пҐ я■ п╡ п·п▒п·п╔. п├пҐп╟п╨я┬п╣ `const S: TStatus = stOk; S <> stOk`
      п©п╟пЄп╟п╩п╬ пЇ ceTypeMismatch. }
    if not IsComparison(Op) or
       ((L.Desc >= 0) and (R.Desc >= 0) and (L.Desc <> R.Desc)) then
    begin
      Fail(ceTypeMismatch, Node);
      Exit;
    end;
  end;

  { п░я─п╦я└п╪п╣я┌п╦п╨п╟ п╡п╨п╟пЇя√п╡пҐп╦п╨я√п╡ п╪я┐я│п╦я┌я▄ п╠я┐я┌п╦ п■п· п©п╣я─п╣п╡я√я─п╨п╦ пЇп╠я√пЁя┐ п╨п╩п╟я│я√п╡:
    я┐ PByte + 2 п╩я√п╡п╬я─я┐я┤ ecP, п©я─п╟п╡п╬я─я┐я┤ ecS, я√ п©п╣я─п╣п╡я√я─п╨п╟ я√пҐп╟п╨я┬п╣ п©п╟пЄп╟я■. }
  if (L.Cls = ecP) and
     ((Op = Ord(tkPlus)) or (Op = Ord(tkMinus))) and
     ClassIsInt(R.Cls) then
  begin
    { FPC п╪п╟я│я┬я┌п╟п╠я┐я■ пЇя│я┐п╡ пҐп╟ я─п╬пЇп╪я√я─ я├я√п╩я▄п╬п╡п╬пЁп╬ я┌п╦п©я┐: ^LongInt + 1
      пЇя│я┐п╡п╟я■ пҐп╟ 4 п╠п╟п╧я┌п╦, PByte + 1 - пҐп╟ п╬пЄп╦пҐ. п÷п╣я─п╣п╡я√я─п╣пҐп╬ пҐп╟ п╣я┌п╟п╩п╬пҐя√. }
    ElemSize := 1;
    if (L.Desc >= 0) and IsPointerDesc(L.Desc) and
       (Descs[L.Desc].Target >= 0) then
      ElemSize := Descs[Descs[L.Desc].Target].Size;
    if ElemSize < 1 then
      ElemSize := 1;
    if ElemSize > 1 then
    begin
      Emit3($48, $69, $C9);              { imul rcx, rcx, imm32 }
      EmitNumber(ElemSize, 4);
    end;
    if Op = Ord(tkPlus) then
      Emit3($48, $01, $C8)               { add rax, rcx }
    else
      Emit3($48, $29, $C8);              { sub rax, rcx }
    Result := ExprOfDesc(L.Desc);
    Result.IsConst := False;
    Exit;
  end;

  if L.Cls <> R.Cls then
  begin
    if not (ClassIsInt(L.Cls) and ClassIsInt(R.Cls)) then
    begin
      Fail(ceTypeMismatch, Node);
      Exit;
    end;
  end;

  if L.Cls = ecB then
  begin
    if Op = Ord(tkXor) then
    begin
      Emit3($48, $31, $C8);              { xor rax, rcx }
      Result := ExprOfType(ttBoolean);
      Exit;
    end;
    Code := ComparisonCode(Op, False);
    if (Code = 0) or not ((Op = Ord(tkEqual)) or (Op = Ord(tkNotEqual))) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    Emit3($48, $39, $C8);
    Emit3($0F, Code, $C0);
    Emit3($0F, $B6, $C0);
    Result := ExprOfType(ttBoolean);
    Exit;
  end;

  if L.Cls = ecC then
  begin
    Code := ComparisonCode(Op, False);
    if Code = 0 then
    begin
      Fail(ceTypeMismatch, Node);
      Exit;
    end;
    Emit3($48, $39, $C8);
    Emit3($0F, Code, $C0);
    Emit3($0F, $B6, $C0);
    Result := ExprOfType(ttBoolean);
    Exit;
  end;

  if L.Cls = ecP then
  begin
    if ((Op <> Ord(tkEqual)) and (Op <> Ord(tkNotEqual))) or
       ((L.Desc >= 0) and (R.Desc >= 0) and (L.Desc <> R.Desc)) then
    begin
      Fail(ceTypeMismatch, Node);
      Exit;
    end;
    Emit3($48, $39, $C8);
    Emit3($0F, ComparisonCode(Op, False), $C0);
    Emit3($0F, $B6, $C0);
    Result := ExprOfType(ttBoolean);
    Exit;
  end;

  { п÷п╬я─я√п╡пҐя▐пҐпҐя▐ QWord я√пЇ 32-п╠я√я┌пҐп╦п╪ п╬п©п╣я─п╟пҐпЄп╬п╪. FPC я─п╬пЇя┬п╦я─я▌я■ п╡я┐пІя┤п╦п╧ п╬п©п╣я─п╟пҐпЄ
    пЄп╬пЄп╟п╡п╟пҐпҐя▐п╪ пҐя┐п╩я√п╡, п╟ пҐп╣ пЇпҐп╟п╨п╟, я√ п©п╬я─я√п╡пҐя▌я■ п╠п╣пЇпЇпҐп╟п╨п╬п╡п╬: пҐп╟ 3.2.2
    QWord(5) > LongInt(-1) пЄп╟я■ FALSE (п╠п╬ -1 я│я┌п╟я■ $FFFFFFFF), п╟
    QWord(2^32) > LongWord(4000000000) - TRUE. п╒п╬п╪я┐ п╬п╠пҐя┐п╩я▐я■п╪п╬ я│я┌п╟я─я┬я√ 32 п╠я√я┌п╦
    п╡я┐пІя┤п╬пЁп╬ п╬п©п╣я─п╟пҐпЄп╟ п╧ п╠п╣я─п╣п╪п╬ п╠п╣пЇпЇпҐп╟п╨п╬п╡п╦п╧ п╨п╬пЄ я┐п╪п╬п╡пҐп╬пЁп╬ п©п╣я─п╣я┘п╬пЄя┐.
    QWord п©я─п╬я┌п╦ Int64 п╩п╦я┬п╟я■я┌я▄я│я▐ п╡я√пЄп╪п╬п╡п╬я▌: я┌п╟п╪ п╬п╠п╦пЄп╡п╟ п╬п©п╣я─п╟пҐпЄп╦ 64-п╠я√я┌пҐя√,
    я√ пЇпҐп╟п╨ я│п©я─п╟п╡пЄя√ пҐп╣ п╡п╦пЇпҐп╟я┤п╣пҐп╦п╧. п║я┌п╟п╩я√ пҐп╣ я┤я√п©п╟я■п╪п╬ - я≈я┘ я─п╬пЇп╠п╦я─п╟я■ CombineInts. }
  if IsComparison(Op) and not L.IsConst and not R.IsConst and
     ((L.Cls = ecU) <> (R.Cls = ecU)) and
     (((L.Cls = ecU) and (L.Bits = 64) and (R.Bits <= 32)) or
      ((R.Cls = ecU) and (R.Bits = 64) and (L.Bits <= 32))) then
  begin
    if L.Cls = ecU then
      Emit2($89, $C9)                    { mov ecx, ecx: я│я┌п╟я─я┬я√ 32 п╠я√я┌п╦ - пҐя┐п╩я√ }
    else
      Emit2($89, $C0);                   { mov eax, eax }
    Emit3($48, $39, $C8);                { cmp rax, rcx }
    Emit3($0F, ComparisonCode(Op, True), $C0);
    Emit3($0F, $B6, $C0);                { movzx eax, al }
    Result := ExprOfType(ttBoolean);
    Exit;
  end;

  if not CombineInts(L, R, Cls, not IsComparison(Op)) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  Unsigned := Cls = ecU;

  if IsComparison(Op) then
  begin
    Emit3($48, $39, $C8);                { cmp rax, rcx }
    Emit3($0F, ComparisonCode(Op, Unsigned), $C0);
    Emit3($0F, $B6, $C0);                { movzx eax, al }
    Result := ExprOfType(ttBoolean);
    Exit;
  end;

  Result.Cls := Cls;
  Result.Bits := L.Bits;
  if R.Bits > Result.Bits then
    Result.Bits := R.Bits;
  Result.Narrow := L.Narrow or R.Narrow;
  Result.TypeId := ttNone;

  if Op = Ord(tkPlus) then
    Emit3($48, $01, $C8)
  else if Op = Ord(tkMinus) then
    Emit3($48, $29, $C8)
  else if Op = Ord(tkStar) then
    Emit4($48, $0F, $AF, $C1)
  else if Op = Ord(tkAnd) then
    Emit3($48, $21, $C8)
  else if Op = Ord(tkOr) then
    Emit3($48, $09, $C8)
  else if Op = Ord(tkXor) then
    Emit3($48, $31, $C8)
  else if (Op = Ord(tkDiv)) or (Op = Ord(tkMod)) then
  begin
    DivideByZeroTrap;
    if Unsigned then
    begin
      Emit2($31, $D2);                   { xor edx, edx }
      Emit3($48, $F7, $F1);              { div rcx }
    end
    else
    begin
      Emit2($48, $99);                   { cqo }
      Emit3($48, $F7, $F9);              { idiv rcx }
    end;
    if Op = Ord(tkMod) then
      Emit3($48, $89, $D0);              { mov rax, rdx }
  end
  else
    Fail(ceUnsupported, Node);
end;

function Unary(Node: TAstNodeId; Op: LongInt): TExpr;
var
  E: TExpr;
  D: LongInt;
  Operand: TAstNodeId;
  Writable: Boolean;
begin
  if Op = Ord(tkAt) then
  begin
    Result := ConstExprOf(ecS, 0);
    Result.IsConst := False;
    Operand := Tree^.Nodes[Node].FirstChild;
    while (Tree^.Nodes[Operand].Kind = akExpression) and
          (Tree^.Nodes[Operand].FirstChild = Tree^.Nodes[Operand].LastChild) do
      Operand := Tree^.Nodes[Operand].FirstChild;
    if (Tree^.Nodes[Operand].Kind = akIdentifier) and
       (CalledRoutine(Operand) >= 0) then
    begin
      { @п÷я√пЄп©я─п╬пЁя─п╟п╪п╟: п╟пЄя─п╣я│п╟ п╡я┘п╬пЄя┐; п╟я│п╣п╪п╠п╩п╣я─пҐя√ п╪п╟я▌я┌я▄ я√пҐя┬я┐ п╨п╬пҐп╡п╣пҐя├я√я▌ - п╡я√пЄп╪п╬п╡п╟. }
      D := CalledRoutine(Operand);
      if Routines[D].IsAsm then
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
      Emit3($48, $8D, $05);              { lea rax, [rip + disp32] }
      EmitCallTarget(D);
      Result := ExprOfDesc(PointerTo(-1, Node));
      Exit;
    end;
    if not IsDesignatorNode(Tree^.Nodes[Node].FirstChild) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    Designator(Tree^.Nodes[Node].FirstChild, D, Writable);
    if Failure <> ceNone then
      Exit;
    if (D < 0) or not Writable then
    begin
      Fail(ceTypeMismatch, Node);
      Exit;
    end;
    Result := ExprOfDesc(PointerTo(D, Node));
    Exit;
  end;
  E := Expression(Tree^.Nodes[Node].FirstChild);
  Result := E;
  Result.IsConst := False;
  Result.TypeId := ttNone;
  if Failure <> ceNone then
    Exit;
  if IsEnumerationDesc(E.Desc) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  if Op = Ord(tkNot) then
  begin
    if E.Cls = ecB then
      Emit4($48, $83, $F0, $01)          { xor rax, 1 }
    else if ClassIsInt(E.Cls) and not E.Narrow then
      Emit3($48, $F7, $D0)               { not rax }
    else
      Fail(ceUnsupported, Node);
  end
  else if Op = Ord(tkMinus) then
  begin
    if E.Cls = ecS then
    begin
      Emit3($48, $F7, $D8);              { neg rax }
      Result.Narrow := False;
      if Result.Bits < 32 then
        Result.Bits := 32;
    end
    else
      Fail(ceUnsupported, Node);
  end
  else if Op = Ord(tkPlus) then
  begin
    if not ClassIsInt(E.Cls) then
      Fail(ceTypeMismatch, Node);
  end
  else
    Fail(ceUnsupported, Node);
end;

{ ParamCount returns argc minus argv[0]. }
procedure EmitParamCount;
begin
  Emit3($49, $8B, $87);  { mov rax, [r15+ArgvSlot] }
  EmitNumber(LongWord(ArgvSlot), 4);
  Emit2($8B, $00);       { mov eax, [rax] - argc }
  Emit2($FF, $C8);       { dec eax - argc - 1 }
end;

{ Ord я√ Chr. }
function Intrinsic(Node: TAstNodeId; Callee: TAstNodeId): TExpr;
var
  Argument, Inner: TAstNodeId;
  E: TExpr;
  Symbol: TSymbol;
  D, D2, Index, Disp: LongInt;
  Writable: Boolean;
begin
  Result := ConstExprOf(ecS, 0);
  Result.IsConst := False;
  Argument := Tree^.Nodes[Callee].NextSibling;
  if (Argument < 0) or (Tree^.Nodes[Argument].NextSibling >= 0) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  { Low(X)/High(X) - п╪п╣пІя√ п╪п╟я│п╦п╡я┐ X. Expression пҐп╟ п╪п╟я│п╦п╡я√ п╡я√пЄп╪п╬п╡п╩я▐я■
    (я│п╦п╪п╡п╬п╩ п╪п╟я■ TypeId = ttNone я√ пҐп╣ я■ п╡п╨п╟пЇя√п╡пҐп╦п╨п╬п╪), я┌п╬п╪я┐ п╪п╣пІя√ п╠п╣я─п╣п╪п╬
    пЇ пЄп╣я│п╨я─п╦п©я┌п╬я─п╟ я│п╦п╪п╡п╬п╩я┐, я▐п╨ SizeOf п╠п╣я─п╣ Size. п≈пҐп╟я┤п╣пҐпҐя▐ п╨п╩п╟пЄп╣п╪п╬ п╡ rax
    я│п╟п╪я√: п╨п╬пҐя┌я─п╟п╨я┌ Intrinsic - "пЇпҐп╟я┤п╣пҐпҐя▐ п╡пІп╣ п╡ rax". }
  if NameIs(Callee, 'low') or NameIs(Callee, 'high') then
  begin
    Inner := Argument;
    while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
      Inner := Tree^.Nodes[Inner].LastChild;
    D := -1;
    FillChar(Symbol, SizeOf(Symbol), 0);
    if (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akIdentifier) and
       FindSymbol(Inner, Symbol) then
      D := Symbol.Desc;
    { High(List) пЄп╩я▐ п╡я√пЄп╨я─п╦я┌п╬пЁп╬ п╪п╟я│п╦п╡я┐: пЄп╬п╡пІп╦пҐп╟ п╩п╣пІп╦я┌я▄ я┐ п©я─п╦я┘п╬п╡п╟пҐп╬п╪я┐ я│п╩п╬я┌я√
      я─п╟п╪п╨п╦, я┌п╬пІ п╠п╣я─п╣п╪п╬ я≈я≈ пЇп╡я√пЄя┌п╦, п╟ пҐп╣ пЇ пЄп╣я│п╨я─п╦п©я┌п╬я─п╟ я┌п╦п©я┐. }
    if (D >= 0) and IsOpenArrayDesc[D] and (Current >= 0) then
    begin
      Index := Routines[Current].ParameterCount - 1 -
        ((Symbol.Displacement - 16) div 8);
      if (Index >= 0) and (Index < Routines[Current].ParameterCount) and
         (Routines[Current].HiddenOf[Index] >= 0) then
      begin
        Disp := 16 + 8 * (Routines[Current].ParameterCount - 1 -
          Routines[Current].HiddenOf[Index]);
        EmitLoad(ttInt64, plFrame, Disp, 0);
        if NameIs(Callee, 'high') then
        begin
          LoadImmediate(2, 1);
          Emit3($48, $29, $D0);          { sub rax, rdx: High = Length - 1 }
        end;
        Result := ExprOfType(ttLongInt);
        Result.IsConst := False;
        Exit;
      end;
    end;
    if (D >= 0) and (Descs[D].Kind = dkArray) then
    begin
      if NameIs(Callee, 'high') then
        LoadImmediate(0, Descs[D].Hi)
      else
        LoadImmediate(0, Descs[D].Lo);
      Result := ExprOfType(ttLongInt);
      Result.IsConst := False;
      Exit;
    end;
    { High(T)/Low(T) пЄп╩я▐ я┌п╦п©я┐: п╪п╣пІя√ я│п╟п╪п╬пЁп╬ я┌п╦п©я┐, я▐п╨ High(QWord).
      п├п╪'я▐ п©п╣я─п╣п╩я√п╨я┐ п╡ пЄя┐пІп╨п╟я┘ п©я─п╦я┘п╬пЄп╦я┌я▄ я▐п╨ akIdentifier, п╟ пҐп╣ akNamedType,
      я┌п╬пІ ResolveType п╧п╬пЁп╬ пҐп╣ пЇпҐп╟я■: я│п©п╣я─я┬я┐ п©я─п╬п╠я┐я■п╪п╬ я√п╪'я▐ п╬пЁп╬п╩п╬я┬п╣пҐп╬пЁп╬ я┌п╦п©я┐. }
    D := -1;
    if Inner >= 0 then
      if (Tree^.Nodes[Inner].Kind = akIdentifier) and
         IsKnownTypeName(Tree^.Nodes[Inner].StartOffset, NodeLength(Inner)) then
        D := NamedTypeDesc(Inner)
      else
        D := ResolveType(Inner);
    if D >= 0 then
    begin
      { п°п╣пІя√ я■ п╩п╦я┬п╣ п╡ я│п╨п╟п╩я▐я─я√п╡ я√ п©п╣я─п╣п╩я√п╨я√п╡; пЇп╟п©п╦я│ я┤п╦ п╪п╟я│п╦п╡ я┌я┐я┌ - п╡я√пЄп╪п╬п╡п╟,
        я▐п╨ я┐ FPC, п╟ пҐп╣ я┌п╦я┘п╦п╧ пҐя┐п╩я▄. }
      if not (Descs[D].Kind in [dkScalar, dkEnum]) then
      begin
        Fail(ceTypeMismatch, Inner);
        Exit;
      end;
      if NameIs(Callee, 'high') then
        LoadImmediate(0, TypeLimit(D, True))
      else
        LoadImmediate(0, TypeLimit(D, False));
      { п÷п╣я─п╣п╩я√п╨ п╩п╦я┬п╟я■я┌я▄я│я▐ п©п╣я─п╣п╩я√п╨п╬п╪: Ord(High(TEnum)) п╪п╟я■ п╠п╟я┤п╦я┌п╦ я┌п╬п╧ я│п╟п╪п╦п╧
        пЄп╣я│п╨я─п╦п©я┌п╬я─, я√пҐп╟п╨я┬п╣ Ord п╡я√пЄп╪п╬п╡п╦я┌я▄ пҐп╟ п╠п╣пЇпЇпҐп╟п╨п╬п╡п╬п╪я┐ пЇпҐп╟я┤п╣пҐпҐя√. }
      Result := ExprOfDesc(D);
      Result.IsConst := False;
      Exit;
    end;
    Fail(ceTypeMismatch, Node);
    Exit;
  end;

  { Length(ShortString): п╠п╟п╧я┌ пЄп╬п╡пІп╦пҐп╦ п╩п╣пІп╦я┌я▄ п©п╣я─я┬п╦п╪, я▐п╨ я┐ FPC. Expression пҐп╟
    п╪п╟я│п╦п╡я√ п╡я√пЄп╪п╬п╡п╩я▐я■, я┌п╬пІ п╟пЄя─п╣я│я┐ п╠п╣я─п╣ Designator, п╟ пЇ пҐп╣я≈ - п╬пЄп╦пҐ п╠п╟п╧я┌. }
  if NameIs(Callee, 'length') then
  begin
    Inner := Argument;
    while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
      Inner := Tree^.Nodes[Inner].LastChild;
    D := -1;
    FillChar(Symbol, SizeOf(Symbol), 0);
    if (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akIdentifier) and
       FindSymbol(Inner, Symbol) then
      D := Symbol.Desc;
    if (D < 0) or not Descs[D].ShortStr then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    Designator(Inner, D2, Writable);
    if Failure = ceNone then
      Emit3($0F, $B6, $00);              { movzx eax, byte [rax] }
    Result := ExprOfType(ttLongInt);
    Result.IsConst := False;
    Exit;
  end;

  E := Expression(Argument);
  if Failure <> ceNone then
    Exit;
  if NameIs(Callee, 'ord') then
  begin
    if (E.Cls = ecU) and not IsEnumerationDesc(E.Desc) then
      Fail(ceUnsupported, Node);
    Result := ExprOfType(ttLongInt);
  end
  else
  begin
    if E.Cls <> ecS then
      Fail(ceTypeMismatch, Node);
    Emit3($0F, $B6, $C0);                { movzx eax, al }
    Result := ExprOfType(ttChar);
  end;
end;

{ п÷я─п╦п╡п╣пЄп╣пҐпҐя▐ я├я√п╩п╬пЁп╬ пЄп╬ я├я√п╩п╬пЁп╬ я┌п╦п©я┐: T(X). п═п╬пЇя┬п╦я─п╣пҐпҐя▐ я┤п╦ п╬п╠я─я√пЇп╟пҐпҐя▐ п╡ rax. }
{ п├п╪'я▐ я┌п╦п©я┐-п╡п╨п╟пЇя√п╡пҐп╦п╨п╟ пЄп╩я▐ п©я─п╦п╡п╣пЄп╣пҐпҐя▐ PQ(X), Pointer(X), PByte(X); -1, я▐п╨я┴п╬ я├п╣ пҐп╣ п╡я√пҐ. }
function CastPointerDesc(Callee: TAstNodeId): LongInt;
var
  Offset, Length, Index: LongInt;
begin
  CastPointerDesc := -1;
  Offset := Tree^.Nodes[Callee].StartOffset;
  Length := NodeLength(Callee);
  { `Pointer` - п╨п╩я▌я┤п╬п╡п╣ я│п╩п╬п╡п╬, я┌п╬пІ п╡я┐пЇп╬п╩ п╪п╬пІп╣ п╠я┐я┌п╦ пҐп╣ akIdentifier.
    п÷п╣я─п╣п╡я√я─я▐я■п╪п╬ п╧п╬пЁп╬ п■п· п©п╣я─п╣п╡я√я─п╨п╦ п╡п╦пЄя┐, я√пҐп╟п╨я┬п╣ Pointer(X) пҐп╣ п©я─п╟я├я▌я■
    п╡пЇп╟пЁп╟п╩я√, я┘п╬я┤ PointerTo(-1) пЄп╩я▐ пҐя▄п╬пЁп╬ п╡пІп╣ я■. }
  if WordIs(Offset, Length, 'pointer') then
  begin
    CastPointerDesc := PointerTo(-1, Callee);
    Exit;
  end;
  if Tree^.Nodes[Callee].Kind <> akIdentifier then
    Exit;
  if WordIs(Offset, Length, 'pointer') then CastPointerDesc := PointerTo(-1, Callee)
  else if WordIs(Offset, Length, 'pbyte') then CastPointerDesc := PointerTo(Ord(ttByte), Callee)
  else if WordIs(Offset, Length, 'pword') then CastPointerDesc := PointerTo(Ord(ttWord), Callee)
  else if WordIs(Offset, Length, 'plongword') or WordIs(Offset, Length, 'pdword') then
    CastPointerDesc := PointerTo(Ord(ttLongWord), Callee)
  else if WordIs(Offset, Length, 'pqword') then CastPointerDesc := PointerTo(Ord(ttQWord), Callee)
  else if WordIs(Offset, Length, 'plongint') then CastPointerDesc := PointerTo(Ord(ttLongInt), Callee)
  else if WordIs(Offset, Length, 'pint64') then CastPointerDesc := PointerTo(Ord(ttInt64), Callee)
  else if WordIs(Offset, Length, 'pansichar') or WordIs(Offset, Length, 'pchar') then
    CastPointerDesc := PointerTo(Ord(ttChar), Callee)
  else
  begin
    Index := FindUserType(Offset, Length);
    if (Index >= 0) and (Descs[UserTypes[Index].Desc].Kind = dkPointer) then
      CastPointerDesc := UserTypes[Index].Desc;
  end;
end;

{ п÷я─п╦п╡п╣пЄп╣пҐпҐя▐ п╡п╨п╟пЇя√п╡пҐп╦п╨п╟: пЇ я√пҐя┬п╬пЁп╬ п╡п╨п╟пЇя√п╡пҐп╦п╨п╟ я┤п╦ пЇ я├я√п╩п╬пЁп╬ (п╟пЄя─п╣я│п╟). }
function PointerCast(Node, Callee: TAstNodeId; D: LongInt): TExpr;
var
  Argument: TAstNodeId;
  E: TExpr;
begin
  Result := ConstExprOf(ecS, 0);
  Result.IsConst := False;
  Argument := Tree^.Nodes[Callee].NextSibling;
  if (Argument < 0) or (Tree^.Nodes[Argument].NextSibling >= 0) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  E := Expression(Argument);
  if Failure <> ceNone then
    Exit;
  if (E.Cls <> ecP) and (E.Cls <> ecS) and (E.Cls <> ecU) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  Result := ExprOfDesc(D);
end;

function CastExpression(Node: TAstNodeId; Callee: TAstNodeId): TExpr;
var
  Argument: TAstNodeId;
  E: TExpr;
  T: TTypeId;
begin
  Result := ConstExprOf(ecS, 0);
  Result.IsConst := False;
  Argument := Tree^.Nodes[Callee].NextSibling;
  if (Argument < 0) or (Tree^.Nodes[Argument].NextSibling >= 0) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  T := TypeByName(Tree^.Nodes[Callee].StartOffset, NodeLength(Callee));
  E := Expression(Argument);
  if Failure <> ceNone then
    Exit;
  { п▓п╨п╟пЇя√п╡пҐп╦п╨ - я├п╣ п╡пІп╣ 64-п╠я√я┌пҐп╣ пЇпҐп╟я┤п╣пҐпҐя▐, я┌п╬пІ п©я─п╦п╡п╣пЄп╣пҐпҐя▐ пЄп╬ я├я√п╩п╬пЁп╬
    пҐя√я┤п╬пЁп╬ пҐп╣ п╨п╬пЄя┐я■, п╩п╦я┬п╣ пЇп╪я√пҐя▌я■ я┌п╦п©. п║п╟п╪п╣ я┌п╟п╨ я▐пЄя─п╬ я─п╟я┘я┐я■
    PtrUInt(P) я√ LongInt(P). }
  if (E.Cls <> ecS) and (E.Cls <> ecU) and (E.Cls <> ecC) and
     (E.Cls <> ecP) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  case T of
    ttByte, ttChar: Emit3($0F, $B6, $C0);          { movzx eax, al }
    ttWord: Emit3($0F, $B7, $C0);                  { movzx eax, ax }
    ttLongWord: Emit2($89, $C0);                   { mov eax, eax }
    ttShortInt: Emit4($48, $0F, $BE, $C0);         { movsx rax, al }
    ttSmallInt: Emit4($48, $0F, $BF, $C0);         { movsx rax, ax }
    ttLongInt: Emit3($48, $63, $C0);               { movsxd rax, eax }
  end;
  Result := ExprOfType(T);
end;

{ ---------- п╡п╠я┐пЄп╬п╡п╟пҐп╟ Copy пЄп╩я▐ ShortString ---------- }

{ Copy(S, Index, Count) - я│п╟п╪п╣ п╡п╦п╨п╩п╦п╨, п╟ пҐп╣ я√п╪'я▐ пЇп╪я√пҐпҐп╬я≈ я┤п╦ я┌п╦п©я┐. }
function IsCopyCall(Node: TAstNodeId): Boolean;
begin
  IsCopyCall := (Node >= 0) and (Tree^.Nodes[Node].Kind = akCallExpression) and
    NameIs(Tree^.Nodes[Node].FirstChild, 'copy');
end;

{ Copy(S, Index, Count) п©п╦я┬п╣ п÷п═п╞п°п· п╡ п╪я√я│я├п╣ п©я─п╦пЇпҐп╟я┤п╣пҐпҐя▐: пҐп╟ п╡я┘п╬пЄя√ rax -
  п╟пЄя─п╣я│п╟ 256-п╠п╟п╧я┌п╬п╡п╬пЁп╬ ShortString-п©я─п╦пЇпҐп╟я┤п╣пҐпҐя▐.

  п·п╨я─п╣п╪п╬пЁп╬ п╠я┐я└п╣я─п╟ п©я√пЄ я─п╣пЇя┐п╩я▄я┌п╟я┌ пҐп╣п╪п╟я■ пҐп╟п╡п╪п╦я│пҐп╬. п║п©я√п╩я▄пҐп╦п╧ п╠я┐я└п╣я─ пЇя─п╬п╠п╦п╡ п╠п╦
  пЄп╡п╟ Copy п╡ п╬пЄпҐп╬п╪я┐ п╡п╦я─п╟пЇя√ я┌п╦я┘п╬ пЇп╟п╩п╣пІпҐп╦п╪п╦ п╬пЄп╦пҐ п╡я√пЄ п╬пЄпҐп╬пЁп╬ (`F(Copy(A,...),
  Copy(B,...))` - п©п╣я─я┬п╦п╧ п╟я─пЁя┐п╪п╣пҐя┌ п©п╬я┤п╟п╡ п╠п╦ я┤п╦я┌п╟я┌п╦ пЄп╟пҐя√ пЄя─я┐пЁп╬пЁп╬), п╟ п╠я┐я└п╣я─
  пҐп╟ п╪п╟п╧пЄп╟пҐя┤п╦п╨ п╡п╦п╨п╩п╦п╨я┐ п╡п╦п╪п╟пЁп╟п╡ п╠п╦ пЇпҐп╟я┌п╦ пҐп╟п©п╣я─п╣пЄ, я│п╨я√п╩я▄п╨п╦ я≈я┘ я┐ я┌я√п╩я√. п╒п╬п╪я┐
  Copy п©я√пЄя┌я─п╦п╪п╟пҐп╟ я─я√п╡пҐп╬ я┌п╟п╪, пЄп╣ п©я─п╦пЇпҐп╟я┤п╣пҐпҐя▐ п╡пІп╣ п╡я√пЄп╬п╪п╣ - `X := Copy(...)`
  я√ `Exit(Copy(...))`; я┐ я─п╣я┬я┌я√ п╪я√я│я├я▄ Expression п╡я√пЄп╪п╬п╡п╩я▐я■, п╟ пҐп╣ п╡п╦пЁп╟пЄя┐я■
  п╠я┐я└п╣я─.

  п║п╣п╪п╟пҐя┌п╦п╨п╟ - я▐п╨ я┐ FPC: Index < 1 пЇп╡п╬пЄп╦я┌я▄я│я▐ пЄп╬ 1, Count <= 0 п╟п╠п╬
  Index > Length(S) пЄп╟я▌я┌я▄ п©п╬я─п╬пІпҐя√п╧ я─я▐пЄп╬п╨, пЄп╬п╡пІп╦пҐп╟ п╬п╠я─я√пЇп╟я■я┌я▄я│я▐ пЄп╬
  Length(S) - Index + 1. }
procedure EmitCopyToDest(Node: TAstNodeId);
var
  Callee, Source, IndexNode, CountNode, Inner: TAstNodeId;
  Symbol: TSymbol;
  D, D2, ClampIndex, ClampCount, None, Empty, Done: LongInt;
  Writable: Boolean;
  E: TExpr;
begin
  Callee := Tree^.Nodes[Node].FirstChild;
  Source := Tree^.Nodes[Callee].NextSibling;
  IndexNode := -1;
  CountNode := -1;
  if Source >= 0 then
    IndexNode := Tree^.Nodes[Source].NextSibling;
  if IndexNode >= 0 then
    CountNode := Tree^.Nodes[IndexNode].NextSibling;
  if (CountNode < 0) or (Tree^.Nodes[CountNode].NextSibling >= 0) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  { п■пІп╣я─п╣п╩п╬ - п╪я√я│я├п╣ ShortString: пЇп╪я√пҐпҐп╟, п©п╟я─п╟п╪п╣я┌я─ я┤п╦ п╣п╩п╣п╪п╣пҐя┌. }
  Inner := Source;
  while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
    Inner := Tree^.Nodes[Inner].LastChild;
  D := -1;
  FillChar(Symbol, SizeOf(Symbol), 0);
  if (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akIdentifier) and
     FindSymbol(Inner, Symbol) then
    D := Symbol.Desc;
  if (D < 0) or not Descs[D].ShortStr then
  begin
    Fail(ceTypeMismatch, Source);
    Exit;
  end;
  Emit($50);                             { push rax: п©я─п╦пЇпҐп╟я┤п╣пҐпҐя▐ }
  Designator(Inner, D2, Writable);       { rax: п╟пЄя─п╣я│п╟ пЄпІп╣я─п╣п╩п╟ }
  if Failure <> ceNone then
    Exit;
  Emit($50);                             { push rax: пЄпІп╣я─п╣п╩п╬ }
  E := Expression(IndexNode);
  if Failure <> ceNone then
    Exit;
  if not ClassIsInt(E.Cls) then
  begin
    Fail(ceTypeMismatch, IndexNode);
    Exit;
  end;
  Emit($50);                             { push rax: Index }
  E := Expression(CountNode);
  if Failure <> ceNone then
    Exit;
  if not ClassIsInt(E.Cls) then
  begin
    Fail(ceTypeMismatch, CountNode);
    Exit;
  end;
  Emit($50);                             { push rax: Count }
  Emit($5A);                             { pop rdx: Count }
  Emit($59);                             { pop rcx: Index }
  Emit($5E);                             { pop rsi: пЄпІп╣я─п╣п╩п╬ }
  Emit($5F);                             { pop rdi: п©я─п╦пЇпҐп╟я┤п╣пҐпҐя▐ }
  Emit3($0F, $B6, $06);                  { movzx eax, byte [rsi]: Length(S) }
  Emit4($48, $83, $F9, $01);             { cmp rcx, 1 }
  ClampIndex := Jump($0F, $8D);          { jge: Index я┐пІп╣ >= 1 }
  Emit($B9); EmitNumber(1, 4);           { mov ecx, 1 }
  Land(ClampIndex);
  Emit3($49, $89, $C0);                  { mov r8, rax }
  Emit3($49, $29, $C8);                  { sub r8, rcx }
  Emit3($49, $FF, $C0);                  { inc r8: Length - Index + 1 }
  Empty := Jump($0F, $8E);               { jle: пЇп╟ п╨я√пҐя├п╣п╪ я─я▐пЄп╨п╟ }
  Emit3($4C, $39, $C2);                  { cmp rdx, r8 }
  ClampCount := Jump($0F, $8E);          { jle: Count п╪п╣пҐя┬п╦п╧ пЇп╟ п╩п╦я┬п╬п╨ }
  Emit3($4C, $89, $C2);                  { mov rdx, r8 }
  Land(ClampCount);
  Emit3($48, $85, $D2);                  { test rdx, rdx }
  None := Jump($0F, $8E);                { jle: Count <= 0 }
  Emit2($88, $17);                       { mov [rdi], dl: пЄп╬п╡пІп╦пҐп╟ }
  Emit4($48, $8D, $34, $0E);             { lea rsi, [rsi+rcx] }
  Emit3($48, $FF, $C7);                  { inc rdi }
  Emit3($48, $89, $D1);                  { mov rcx, rdx }
  Emit2($F3, $A4);                       { rep movsb }
  Done := Jump($E9, 0);
  Land(Empty);
  Land(None);
  Emit3($C6, $07, $00);                  { mov byte [rdi], 0: '' }
  Land(Done);
end;

{ п≈пҐп╟я┤п╣пҐпҐя▐ п╩п╦я┬п╟я■я┌я▄я│я▐ п╡ rax. }
function Expression(Node: TAstNodeId): TExpr;
var
  Kind: TAstNodeKind;
  Operation, Routine: LongInt;
  Symbol: TSymbol;
  Callee: TAstNodeId;
  Folded: TExpr;
  Writable: Boolean;
begin
  Result := ConstExprOf(ecS, 0);
  if (Failure <> ceNone) or (Node < 0) then
    Exit;
  if TryConst(Node, Folded) then
  begin
    if Failure = ceNone then
    begin
      LoadImmediate(0, Folded.Value);
      Result := Folded;
    end;
    Exit;
  end;
  if Failure <> ceNone then
    Exit;

  Kind := Tree^.Nodes[Node].Kind;
  Operation := Tree^.Nodes[Node].OperatorCode;

  case Kind of
    { п≈пҐп╟я┤п╣пҐпҐя▐ п╡п╦я─п╟пЇя┐ - п╬я│я┌п╟пҐпҐя√п╧ пҐп╟я┴п╟пЄп╬п╨ п╬п╠пЁп╬я─я┌п╨п╦. }
    akExpression:
      if Operation = Ord(tkLBracket) then
        { п²п╣я│я┌п╟п╩п╟ п╪пҐп╬пІп╦пҐп╟: я┐ я├я√п╧ п©я√пЄп╪пҐп╬пІп╦пҐя√ п╪пҐп╬пІп╦пҐп╟ пЇп╟п╡пІпЄп╦ я│я┌п╟п╩п╟. }
        Fail(ceUnsupported, Node)
      else
        Result := Expression(Tree^.Nodes[Node].LastChild);

    akSetLiteral:
      begin
        { п°пҐп╬пІп╦пҐп╟ я▐п╨ пЇпҐп╟я┤п╣пҐпҐя▐: я│я┌п╟п╩п╟ п╪п╟я│п╨п╟. п²п╣я│я┌п╟п╩я√ п╣п╩п╣п╪п╣пҐя┌п╦
          п╡я√пЄя┘п╦п╩я▐я■п╪п╬ - я┐ я├я√п╧ п©я√пЄп╪пҐп╬пІп╦пҐя√ п╪пҐп╬пІп╦пҐп╟ пЇп╟п╡пІпЄп╦ я│я┌п╟п╩п╟. }
        if TryConst(Node, Folded) then
          Result := Folded
        else
          Fail(ceUnsupported, Node);
      end;

    akIdentifier:
      if FindSymbol(Node, Symbol) then
      begin
        if Symbol.IsConst then
          Fail(ceUnsupported, Node)
        else if Symbol.TypeId <> ttNone then
        begin
          EmitLoad(StoreType(Symbol.Desc), Symbol.Place, Symbol.Displacement,
            Symbol.Level);
          Result := ExprOfDesc(Symbol.Desc);
        end
        else if IsPointerDesc(Symbol.Desc) then
        begin
          EmitLoad(ttInt64, Symbol.Place, Symbol.Displacement, Symbol.Level);
          Result := ExprOfDesc(Symbol.Desc);
        end
        else
          Fail(ceTypeMismatch, Node);
      end
      else
      begin
        { пєя┐пҐп╨я├я√я▐ п╠п╣пЇ п╟я─пЁя┐п╪п╣пҐя┌я√п╡ п╡п╦п╨п╩п╦п╨п╟я■я┌я▄я│я▐ я│п╟п╪п╦п╪ я√п╪п╣пҐп╣п╪. }
        if NameIs(Node, 'paramcount') then
        begin
          if Target <> ctLinux then
            Fail(ceUnsupported, Node)
          else
          begin
            EmitParamCount;
            Result := ExprOfType(ttLongInt);
          end;
          Exit;
        end;
        Routine := CalledRoutine(Node);
        if Routine < 0 then
          Fail(ceUnknownName, Node)
        else if not Routines[Routine].IsFunction then
          Fail(ceTypeMismatch, Node)
        else
        begin
          Invoke(Routine, -1, Node);
          Result := ExprOfDesc(Routines[Routine].ResultDesc);
        end;
      end;

    akCallExpression:
      begin
        Callee := Tree^.Nodes[Node].FirstChild;
        if NameIs(Callee, 'copy') then
        begin
          { Copy п©я√пЄя┌я─п╦п╪п╟пҐп╟ п╩п╦я┬п╣ я┌п╟п╪, пЄп╣ п╡я√пЄп╬п╪п╣ п©я─п╦пЇпҐп╟я┤п╣пҐпҐя▐: `X := Copy(...)`
            я√ `Exit(Copy(...))`. п·п╨я─п╣п╪п╦п╧ п╠я┐я└п╣я─ п©я√пЄ я─п╣пЇя┐п╩я▄я┌п╟я┌ пЇя─п╬п╠п╦п╡ п╠п╦ пЄп╡п╟
            Copy п╡ п╬пЄпҐп╬п╪я┐ п╡п╦я─п╟пЇя√ я┌п╦я┘п╬ пЇп╟п╩п╣пІпҐп╦п╪п╦ п╬пЄп╦пҐ п╡я√пЄ п╬пЄпҐп╬пЁп╬. }
          Fail(ceUnsupported, Node);
          Exit;
        end
        else if NameIs(Callee, 'ord') or NameIs(Callee, 'chr') or
           NameIs(Callee, 'low') or NameIs(Callee, 'high') or
           NameIs(Callee, 'length') then
          Result := Intrinsic(Node, Callee)
        else if IsCastTarget(TypeByName(Tree^.Nodes[Callee].StartOffset,
          NodeLength(Callee))) then
          Result := CastExpression(Node, Callee)
        else if CastPointerDesc(Callee) >= 0 then
          Result := PointerCast(Node, Callee, CastPointerDesc(Callee))
        else
        begin
          Routine := IndirectRoutine(Callee);
          if Routine < 0 then
            Routine := CalledRoutine(Callee);
          if Routine < 0 then
            Fail(ceUnknownName, Node)
          else if not Routines[Routine].IsFunction then
            Fail(ceTypeMismatch, Node)
          else
          begin
            Invoke(Routine, Tree^.Nodes[Callee].NextSibling, Node);
            Result := ExprOfDesc(Routines[Routine].ResultDesc);
          end;
        end;
      end;

    akStringLiteral:
      begin
        Routine := PoolAddLiteral(Node);
        if Failure = ceNone then
          LoadPoolAddress(Routine, Node);
        Result := ExprOfDesc(PointerTo(Ord(ttChar), Node));
      end;

    akUnaryExpression:
      Result := Unary(Node, Operation);

    akBinaryExpression:
      Result := Binary(Node, Operation);

    akFieldExpression, akIndexExpression, akDereferenceExpression:
      begin
        Designator(Node, Routine, Writable);
        Result := LoadValue(Routine, Node);
      end;
  else
    Fail(ceUnsupported, Node);
  end;
end;

{ ---------- п╬п©п╣я─п╟я┌п╬я─п╦ ---------- }

procedure Statement(Node: TAstNodeId); forward;

procedure StoreTo(const Symbol: TSymbol);
begin
  EmitStore(Symbol.TypeId, Symbol.Place, Symbol.Displacement, Symbol.Level);
end;

{ Inc(x) / Inc(x, n) я√ Dec пҐп╟пЄ п╠я┐пЄя▄-я▐п╨п╦п╪ я├я√п╩п╦п╪ п╪я√я│я├п╣п╪. }
procedure IncDec(Node, Callee, Argument: TAstNodeId; Decrement: Boolean);
var
  Step, Target: TAstNodeId;
  D, PtrSize: LongInt;
  Writable: Boolean;
  E: TExpr;
  T: TTypeId;
begin
  if (Argument < 0) or (Tree^.Nodes[Argument].Kind <> akExpression) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  Step := Tree^.Nodes[Argument].NextSibling;
  if (Step >= 0) and (Tree^.Nodes[Step].NextSibling >= 0) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  Target := Tree^.Nodes[Argument].LastChild;
  if ((Tree^.Nodes[Target].Kind = akIdentifier) and
      (Text[Tree^.Nodes[Target].StartOffset] = '(')) or
     not IsDesignatorNode(Target) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  Designator(Target, D, Writable);
  if Failure <> ceNone then
    Exit;
  PtrSize := 0;
  if IsPointerDesc(D) and (Descs[D].Target >= 0) then
  begin
    { Inc(P) / Inc(P, N) я─я┐я┘п╟я■ п╡п╨п╟пЇя√п╡пҐп╦п╨ пҐп╟ я─п╬пЇп╪я√я─ я├я√п╩я√. }
    T := ttInt64;
    PtrSize := Descs[Descs[D].Target].Size;
  end
  else
    T := ScalarOf(D);
  if (not Writable) or ((PtrSize = 0) and not IsInteger(T)) then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  Emit($50);                             { push rax: п╟пЄя─п╣я│п╟ }
  EmitLoadAtRax(T);
  if Step >= 0 then
  begin
    Emit($50);                           { push rax: пЇпҐп╟я┤п╣пҐпҐя▐ }
    E := Expression(Step);
    if Failure <> ceNone then
      Exit;
    { п я─п╬п╨ п╪п╬пІп╣ п╠я┐я┌п╦ п╠п╣пЇпЇпҐп╟п╨п╬п╡п╦п╪: `Inc(Cursor, BlockBytes)`, пЄп╣ п╬п╠п╦пЄп╡п╟ -
      PtrUInt, - я├п╣ пЇп╡п╦я┤п╟п╧пҐп╦п╧ п╨п╬пЄ wsm.kheap. п■п╬пЄп╟п╡п╟пҐпҐя▐ п╡ я─п╣пЁя√я│я┌я─я√ п╡я√пЄ
      пЇпҐп╟п╨п╬п╡п╬я│я┌я√ пҐп╣ пЇп╟п╩п╣пІп╦я┌я▄ (я┌п╬п╧ я│п╟п╪п╦п╧ п╠я√я┌п╬п╡п╦п╧ я─п╣пЇя┐п╩я▄я┌п╟я┌), я┌п╬пІ ecU я┌я┐я┌
      я┌п╟п╨п╦п╧ я│п╟п╪п╦п╧ п©я─п╦пЄп╟я┌пҐп╦п╧, я▐п╨ ecS; п╡я√пЄп╪п╬п╡п╩я▐я■п╪п╬ п╩п╦я┬п╣ пҐп╟ пҐп╣я┤п╦я│п╩п╬п╡п╬п╪я┐. }
    if (E.Cls <> ecS) and (E.Cls <> ecU) then
    begin
      Fail(ceTypeMismatch, Node);
      Exit;
    end;
    if PtrSize > 1 then
    begin
      Emit3($48, $69, $C0);              { imul rax, rax, я─п╬пЇп╪я√я─ я├я√п╩я√ }
      EmitNumber(PtrSize, 4);
    end;
    Emit3($48, $89, $C2);                { mov rdx, rax }
    Emit($58);                           { pop rax }
    if Decrement then
      Emit3($48, $29, $D0)               { sub rax, rdx }
    else
      Emit3($48, $01, $D0);              { add rax, rdx }
  end
  else if PtrSize > 1 then
  begin
    if Decrement then
      Emit2($48, $2D)                    { sub rax, я─п╬пЇп╪я√я─ я├я√п╩я√ }
    else
      Emit2($48, $05);                   { add rax, я─п╬пЇп╪я√я─ я├я√п╩я√ }
    EmitNumber(PtrSize, 4);
  end
  else if Decrement then
    Emit4($48, $83, $E8, $01)            { sub rax, 1 }
  else
    Emit4($48, $83, $C0, $01);           { add rax, 1 }
  Emit($59);                             { pop rcx }
  EmitStoreAtRcx(T);
end;

{ `P^` пҐп╟ пҐп╣я┌п╦п©я√пЇп╬п╡п╟пҐп╬п╪я┐ Pointer: я─п╬пЇя√п╪п╣пҐя┐п╡п╟пҐпҐя▐ пҐп╣ п╪п╟я■ я┌п╦п©я┐, п╟п╩п╣ п╟пЄя─п╣я│п╟ -
  я├п╣ пЇпҐп╟я┤п╣пҐпҐя▐ я│п╟п╪п╬пЁп╬ P. п║п╟п╪п╣ я┌п╟п╨ Move я√ FillChar п╬я┌я─п╦п╪я┐я▌я┌я▄ п╠я┐я└п╣я─ я┐ я▐пЄя─я√. }
function UntypedPointerDeref(Node: TAstNodeId): Boolean;
var
  Base: TAstNodeId;
  Symbol: TSymbol;
begin
  UntypedPointerDeref := False;
  if (Node < 0) or (Tree^.Nodes[Node].Kind <> akDereferenceExpression) then
    Exit;
  Base := Tree^.Nodes[Node].FirstChild;
  if (Base < 0) or (Tree^.Nodes[Base].Kind <> akIdentifier) then
    Exit;
  if not FindSymbol(Base, Symbol) then
    Exit;
  UntypedPointerDeref := IsPointerDesc(Symbol.Desc) and
    (Descs[Symbol.Desc].Target < 0);
end;

{ ---------- п╡п╠я┐пЄп╬п╡п╟пҐя√ Write я√ WriteLn ---------- }

{ п≈п╟п©п╦я│п╟я┌п╦ Length п╠п╟п╧я┌я√п╡ пЇп╟ п╟пЄя─п╣я│п╬я▌ п╡ rsi я┐ stdout: write(1, rsi, Length). }
procedure EmitWriteSyscall(Length: LongInt);
begin
  Emit($BA); EmitNumber(QWord(Length), 4);   { mov edx, Length }
  Emit($BF); EmitNumber(1, 4);               { mov edi, 1 }
  Emit($B8); EmitNumber(1, 4);               { mov eax, 1 - write }
  Emit2($0F, $05);                           { syscall }
end;

{ п⌡я√я┌п╣я─п╟п╩ я┐пІп╣ п╡ п©я┐п╩я√: rax - п╧п╬пЁп╬ п╟пЄя─п╣я│п╟, пЄп╬п╡пІп╦пҐп╟ п╡я√пЄп╬п╪п╟ пЇ п©я┐п╩я┐. }
procedure EmitWriteLiteral(Node: TAstNodeId);
var
  Offset, Length: LongInt;
begin
  Offset := PoolAddLiteral(Node);
  if Failure <> ceNone then
    Exit;
  Length := PoolLength - Offset - 1;         { п©я┐п╩ пЄп╬п©п╦я│я┐я■ пҐя┐п╩я▄ я┐ п╨я√пҐп╣я├я▄ }
  LoadPoolAddress(Offset, Node);
  if Failure <> ceNone then
    Exit;
  Emit3($48, $89, $C6);                      { mov rsi, rax }
  EmitWriteSyscall(Length);
end;

{ rax - я├я√п╩п╣; пЄя─я┐п╨я┐я■п╪п╬ пЄп╣я│я▐я┌п╨п╬п╡п╦п╪, я▐п╨ FPC пЄп╩я▐ пЇпҐп╟п╨п╬п╡п╦я┘ я┌п╦п©я√п╡. п▒я┐я└п╣я─ пҐп╟ 40
  п╠п╟п╧я┌я√п╡ пҐп╟ я│я┌п╣п╨я┐, я├п╦я└я─п╦ п©п╦я┬п╣п╪п╬ пЇ п╨я√пҐя├я▐ пҐп╟пЇп╟пЄ, п©п╬я┌я√п╪ п╬пЄп╦пҐ write. }
procedure EmitWriteInteger;
var
  Positive, Digits, WriteStart: LongInt;
begin
  Emit4($48, $83, $EC, 40);                  { sub rsp, 40 }
  Emit4($4C, $8D, $4C, $24); Emit(40);       { lea r9, [rsp+40] - п╨я√пҐп╣я├я▄ п╠я┐я└п╣я─п╟ }
  Emit3($4D, $89, $C8);                      { mov r8, r9 }
  Emit3($45, $31, $DB);                      { xor r11d, r11d - пЇпҐп╟п╨ пҐп╣ п©п╬я┌я─я√п╠п╣пҐ }
  Emit3($48, $85, $C0);                      { test rax, rax }
  Positive := Jump($0F, $89);                { jns - я┤п╦я│п╩п╬ пЄп╬пЄп╟я┌пҐп╣ }
  Emit3($48, $F7, $D8);                      { neg rax }
  Emit2($41, $BB); EmitNumber(1, 4);         { mov r11d, 1 }
  Land(Positive);
  Emit3($48, $C7, $C1); EmitNumber(10, 4);   { mov rcx, 10 }
  Digits := Size;
  Emit2($31, $D2);                           { xor edx, edx }
  Emit3($48, $F7, $F1);                      { div rcx: rax - я┤п╟я│я┌п╨п╟, rdx - п╬я│я┌п╟я┤п╟ }
  Emit3($80, $C2, 48);                       { add dl, '0' }
  Emit3($49, $FF, $C9);                      { dec r9 }
  Emit3($41, $88, $11);                      { mov [r9], dl }
  Emit3($48, $85, $C0);                      { test rax, rax }
  JumpBack($0F, $85, Digits);                { jnz - я┴п╣ я■ я├п╦я└я─п╦ }
  Emit3($45, $85, $DB);                      { test r11d, r11d }
  WriteStart := Jump($0F, $84);              { jz - п╪я√пҐя┐я│ пҐп╣ п©п╬я┌я─я√п╠п╣пҐ }
  Emit3($49, $FF, $C9);                      { dec r9 }
  Emit4($41, $C6, $01, 45);                  { mov byte [r9], '-' }
  Land(WriteStart);
  Emit3($4C, $89, $CE);                      { mov rsi, r9 - п©п╬я┤п╟я┌п╬п╨ я├п╦я└я─ }
  Emit3($4C, $89, $C2);                      { mov rdx, r8 - п╨я√пҐп╣я├я▄ п╠я┐я└п╣я─п╟ }
  Emit3($48, $29, $F2);                      { sub rdx, rsi - пЄп╬п╡пІп╦пҐп╟ }
  Emit($BF); EmitNumber(1, 4);               { mov edi, 1 }
  Emit($B8); EmitNumber(1, 4);               { mov eax, 1 }
  Emit2($0F, $05);                           { syscall }
  Emit4($48, $83, $C4, 40);                  { add rsp, 40 }
end;

{ rax - п╟пЄя─п╣я│п╟ ShortString; пЄп╬п╡пІп╦пҐп╟ п╩п╣пІп╦я┌я▄ я┐ п╠п╟п╧я┌я√ [0], я▐п╨ я┐ FPC. }
procedure EmitWriteShortString;
begin
  Emit3($0F, $B6, $10);                      { movzx edx, byte [rax] }
  Emit3($48, $FF, $C0);                      { inc rax - п╠п╟п╧я┌п╦ п╧пЄя┐я┌я▄ пЇп╟ [0] }
  Emit3($48, $89, $C6);                      { mov rsi, rax }
  Emit($BF); EmitNumber(1, 4);               { mov edi, 1 }
  Emit($B8); EmitNumber(1, 4);               { mov eax, 1 }
  Emit2($0F, $05);                           { syscall }
end;

{ rax - п╟пЄя─п╣я│п╟ PChar: я─я▐пЄп╬п╨ пЇп╟п╨я√пҐя┤я┐я■я┌я▄я│я▐ пҐя┐п╩п╣п╪, я▐п╨ я┐ FPC. п■п╬п╡пІп╦пҐя┐ п╠п╣я─п╣п╪п╬
  пЇ я│п╟п╪п╬пЁп╬ я─я▐пЄп╨п╟, п╠п╬ Write(PChar) я┐ FPC п©п╦я┬п╣ п╠п╟п╧я┌п╦ пЄп╬ п©п╣я─я┬п╬пЁп╬ #0. }
procedure EmitWritePChar;
var
  Again, Done: LongInt;
begin
  Emit3($48, $89, $C6);                      { mov rsi, rax - п©п╬я┤п╟я┌п╬п╨ я─я▐пЄп╨п╟ }
  Emit2($31, $D2);                           { xor edx, edx - пЄп╬п╡пІп╦пҐп╟ }
  Again := Size;
  Emit4($80, $3C, $16, 0);                   { cmp byte [rsi+rdx], 0 }
  Done := Jump($0F, $84);                    { je - я─я▐пЄп╬п╨ я│п╨я√пҐя┤п╦п╡я│я▐ }
  Emit3($48, $FF, $C2);                      { inc rdx }
  JumpBack($E9, 0, Again);                   { jmp - пҐп╟я│я┌я┐п©пҐп╦п╧ п╠п╟п╧я┌ }
  Land(Done);
  Emit($BF); EmitNumber(1, 4);               { mov edi, 1 }
  Emit($B8); EmitNumber(1, 4);               { mov eax, 1 - write }
  Emit2($0F, $05);                           { syscall }
end;

{ rax - я│п╦п╪п╡п╬п╩ я┐ al; пЄя─я┐п╨я┐я■п╪п╬ п╬пЄп╦пҐ п╠п╟п╧я┌ я√пЇ я│я┌п╣п╨п╟. }
procedure EmitWriteChar;
begin
  Emit4($48, $83, $EC, 8);                   { sub rsp, 8 }
  Emit3($88, $04, $24);                      { mov [rsp], al }
  Emit3($48, $89, $E6);                      { mov rsi, rsp }
  Emit($BA); EmitNumber(1, 4);               { mov edx, 1 }
  Emit($BF); EmitNumber(1, 4);               { mov edi, 1 }
  Emit($B8); EmitNumber(1, 4);               { mov eax, 1 }
  Emit2($0F, $05);                           { syscall }
  Emit4($48, $83, $C4, 8);                   { add rsp, 8 }
end;

procedure EmitWriteNewLine(Node: TAstNodeId);
var
  Offset: LongInt;
begin
  Offset := PoolBegin;
  PoolByte(10, Node);
  PoolByte(0, Node);
  if Failure <> ceNone then
    Exit;
  LoadPoolAddress(Offset, Node);
  if Failure <> ceNone then
    Exit;
  Emit3($48, $89, $C6);                      { mov rsi, rax }
  EmitWriteSyscall(1);
end;

{ Write(a, b, ...) я√ WriteLn(a, b, ...). п п╬пІп╣пҐ п╟я─пЁя┐п╪п╣пҐя┌ пЄя─я┐п╨я┐я■я┌я▄я│я▐ п╬п╨я─п╣п╪п╬,
  я▐п╨ я┐ FPC: я─я▐пЄп╬п╨ - я│п╡п╬я≈п╪п╦ п╠п╟п╧я┌п╟п╪п╦, ShortString - пЄп╬п╡пІп╦пҐп╬я▌ пЇ [0], я├я√п╩п╣ -
  пЄп╣я│я▐я┌п╨п╬п╡п╦п╪, Char - п╬пЄпҐп╦п╪ п╠п╟п╧я┌п╬п╪. WriteLn пЄп╬п©п╦я│я┐я■ #10. }
procedure WriteStatement(Node, Callee, Argument: TAstNodeId);
var
  Arg, Inner: TAstNodeId;
  D: LongInt;
  Writable: Boolean;
  E: TExpr;
begin
  if Target <> ctLinux then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  Arg := Argument;
  while (Arg >= 0) and (Failure = ceNone) do
  begin
    Inner := Arg;
    while (Inner >= 0) and (Tree^.Nodes[Inner].Kind = akExpression) do
      Inner := Tree^.Nodes[Inner].LastChild;
    if Inner < 0 then
    begin
      Fail(ceUnsupported, Arg);
      Exit;
    end;
    if Tree^.Nodes[Inner].Kind = akStringLiteral then
      EmitWriteLiteral(Inner)
    else if IsDesignatorNode(Inner) then
    begin
      Designator(Inner, D, Writable);
      if Failure <> ceNone then
        Exit;
      if Descs[D].ShortStr then
        EmitWriteShortString
      else if IsPointerDesc(D) and (Descs[D].Target = Ord(ttChar)) then
      begin
        { PChar: п╟пЄя─п╣я│п╟ я─я▐пЄп╨п╟ п╡ rax, пЄп╬п╡пІп╦пҐп╟ - пЄп╬ п©п╣я─я┬п╬пЁп╬ пҐя┐п╩я▐. }
        EmitLoadAtRax(StoreType(D));
        EmitWritePChar;
      end
      else if Descs[D].Kind in [dkScalar, dkEnum] then
      begin
        EmitLoadAtRax(StoreType(D));
        if ScalarOf(D) = ttChar then
          EmitWriteChar
        else
          EmitWriteInteger;
      end
      else
        Fail(ceUnsupported, Arg);
    end
    else
    begin
      E := Expression(Inner);
      if Failure <> ceNone then
        Exit;
      if E.Cls = ecC then
        EmitWriteChar
      else if (E.Cls = ecP) and (E.Desc >= 0) and
              (Descs[E.Desc].Target = Ord(ttChar)) then
        EmitWritePChar
      else if (E.Cls = ecS) or (E.Cls = ecU) then
      begin
        ExtendRaxTo(E.TypeId);
        EmitWriteInteger;
      end
      else
        Fail(ceUnsupported, Arg);
    end;
    Arg := Tree^.Nodes[Arg].NextSibling;
  end;
  if (Failure = ceNone) and NameIs(Callee, 'writeln') then
    EmitWriteNewLine(Node);
end;

procedure Call(Node: TAstNodeId);
var
  Callee, Argument, Arg1, Arg2, Arg3, ArgInner, ValueNode: TAstNodeId;
  Routine, ArgDesc, Scratch: LongInt;
  ArgWritable: Boolean;
  After: TTokenKind;
  BackwardJump, DoneJump: LongInt;
begin
  Callee := Tree^.Nodes[Node].FirstChild;
  if Callee < 0 then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  { п║п╣п╩п╣п╨я┌п╬я─п╦ пҐп╟ п╨я┬я┌п╟п╩я┌ P.X пЄп╣я─п╣п╡п╬ пҐп╣ пЇп╠п╣я─я√пЁп╟я■ - пҐп╣ п©я─п╦п╧п╪п╟я■п╪п╬ я≈я┘ п╪п╬п╡я┤п╨п╦. }
  After := TokenAfter(Callee);
  if (After <> tkLParen) and (After <> tkSemicolon) and (After <> tkEnd) and
     (After <> tkElse) and (After <> tkUntil) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  Argument := Tree^.Nodes[Callee].NextSibling;

  if NameIs(Callee, 'halt') or NameIs(Callee, 'runerror') then
  begin
    if Argument < 0 then
      Emit2($31, $C0)            { xor eax, eax }
    else
    begin
      if Tree^.Nodes[Argument].NextSibling >= 0 then
        Fail(ceUnsupported, Node);
      ExpressionFor(Argument, ttLongInt);
    end;
    EmitExit;
  end
  else if NameIs(Callee, 'fillchar') then
  begin
    { FillChar(X, Count, Value): X - пЇп╟ п©п╬я│п╦п╩п╟пҐпҐя▐п╪, я─п╣я┬я┌п╟ - пЇпҐп╟я┤п╣пҐпҐя▐.
      rep stosb: rdi - п╟пЄя─п╣я│п╟, rcx - п╩я√я┤п╦п╩я▄пҐп╦п╨, al - пЇпҐп╟я┤п╣пҐпҐя▐. }
    { п░я─пЁя┐п╪п╣пҐя┌п╦ - я│я┐я│я√пЄп╦-п╬п╠пЁп╬я─я┌п╨п╦ akExpression: [B] [8] [7].
      п■п╩я▐ п╡п╦я─п╟пЇя┐ п╠п╣я─п╣п╪п╬ п╬п╠пЁп╬я─я┌п╨я┐, пЄп╩я▐ п╟пЄя─п╣я│п╦ - я┌п╣, я┴п╬ п╡ пҐя√п╧. }
    Arg1 := Argument;
    Arg2 := Arg1;
    Arg3 := Arg1;
    if Arg1 >= 0 then
      Arg2 := Tree^.Nodes[Arg1].NextSibling;
    if Arg2 >= 0 then
      Arg3 := Tree^.Nodes[Arg2].NextSibling;
    if (Arg1 < 0) or (Arg2 < 0) or (Arg3 < 0) or
       (Tree^.Nodes[Arg3].NextSibling >= 0) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    { п·п╠пЁп╬я─я┌п╨п╟ akExpression пЄп╩я▐ `Q^` п╪п╟я■ п■п▓п├ пЄп╦я┌п╦пҐп╦: я│п╟п╪п╣ я√п╪'я▐ я√
      akDereferenceExpression. п║п©я─п╟п╡пІпҐя√п╧ п╡п╦я─п╟пЇ - п╬я│я┌п╟пҐпҐя▐ пЄп╦я┌п╦пҐп╟: п©п╣я─я┬п╟
      п╩п╦я┬п╣ п©п╬п╡я┌п╬я─я▌я■ я┌п╣п╨я│я┌ я√п╪п╣пҐя√, я√ Designator п©п╬ пҐя√п╧ пЄп╟п╡ п╠п╦ п╟пЄя─п╣я│я┐
      пЇп╪я√пҐпҐп╬я≈-п╡п╨п╟пЇя√п╡пҐп╦п╨п╟, п╟ пҐп╣ я┌п╣, пҐп╟ я┴п╬ п╡п╬пҐп╟ п╡п╨п╟пЇя┐я■. }
    if (Tree^.Nodes[Arg1].Kind = akExpression) and
       (Tree^.Nodes[Arg1].FirstChild >= 0) then
    begin
      ArgInner := Tree^.Nodes[Arg1].FirstChild;
      while Tree^.Nodes[ArgInner].NextSibling >= 0 do
        ArgInner := Tree^.Nodes[ArgInner].NextSibling;
      Arg1 := ArgInner;
    end;
    ExpressionFor(Arg3, ttByte);         { пЇпҐп╟я┤п╣пҐпҐя▐ }
    Emit($50);                           { push rax }
    ExpressionFor(Arg2, ttLongInt);      { п╨я√п╩я▄п╨я√я│я┌я▄ }
    Emit($50);                           { push rax }
    { Designator я│п╟п╪ я─п╬пЇя┐п╪я√я■ akDereferenceExpression: п╟пЄя─п╣я│п╟ пЇп╪я√пҐпҐп╬я≈, п╟
      я┌п╬пЄя√ mov rax, [rax] - я┌п╬п╠я┌п╬ п╟пЄя─п╣я│п╟ я├я√п╩я√, п╟ пҐп╣ п╡п╨п╟пЇя√п╡пҐп╦п╨п╟. п■п╩я▐
      пҐп╣я┌п╦п©я√пЇп╬п╡п╟пҐп╬пЁп╬ Pointer я─п╬пЇя√п╪п╣пҐя┐п╡п╟пҐпҐя▐ я┌п╦п©я┐ пҐп╣ п╪п╟я■, я┌п╬пІ п╟пЄя─п╣я│п╟ - я├п╣
      пЇпҐп╟я┤п╣пҐпҐя▐ я│п╟п╪п╬пЁп╬ п╡п╨п╟пЇя√п╡пҐп╦п╨п╟: FillChar(Block^, SizeOf(Block^), 0). }
    if UntypedPointerDeref(Arg1) then
      Expression(Tree^.Nodes[Arg1].FirstChild)
    else
      Designator(Arg1, ArgDesc, ArgWritable);
    if Failure <> ceNone then
      Exit;
    Emit3($48, $89, $C7);                { mov rdi, rax }
    Emit($59);                           { pop rcx }
    Emit($58);                           { pop rax }
    Emit2($F3, $AA);                     { rep stosb }
  end
  else if NameIs(Callee, 'move') and (CalledRoutine(Callee) < 0) then
  begin
    { п║п╡п╬я▐ п©я√пЄп©я─п╬пЁя─п╟п╪п╟ пЇ я√п╪п╣пҐп╣п╪ Move п╪п╟я■ п©я─я√п╬я─п╦я┌п╣я┌: intrinsic п╩п╦я┬п╣ я┌п╬пЄя√,
      п╨п╬п╩п╦ я┌п╟п╨п╬пЁп╬ я√п╪п╣пҐя√ пҐя√я┘я┌п╬ пҐп╣ п╬пЁп╬п╩п╬я│п╦п╡ (я└я√п╨я│я┌я┐я─п╟ records я┌п╟п╨ я─п╬п╠п╦я┌я▄). }
    { Move(Src, Dest, Count): rep movsb - rdi п©я─п╦пЇпҐп╟я┤п╣пҐпҐя▐, rsi пЄпІп╣я─п╣п╩п╬,
      rcx п╩я√я┤п╦п╩я▄пҐп╦п╨. п÷п╣я─п╣п╨я─п╦я┌я┌я▐ пҐп╣ п©я√пЄя┌я─п╦п╪я┐я■я┌я▄я│я▐: п╨п╬п©я√я▌я■п╪п╬ п╡п©п╣я─п╣пЄ.
      п÷п╬я─я▐пЄп╬п╨ п╟я─пЁя┐п╪п╣пҐя┌я√п╡ - я▐п╨ я┐ FPC: `procedure Move(const source;
      var dest; count: SizeInt)`. п÷п╣я─я┬п╦п╧ п╟я─пЁя┐п╪п╣пҐя┌ - п■п√п∙п═п∙п⌡п·, пЄя─я┐пЁп╦п╧ -
      п©я─п╦пЇпҐп╟я┤п╣пҐпҐя▐. п═п╟пҐя√я┬п╣ я┌я┐я┌ я│я┌п╬я▐п╩п╬ пҐп╟п╡п©п╟п╨п╦: п╬п╠п╦пЄп╡п╟ п╟я─пЁя┐п╪п╣пҐя┌п╦ - п©я─п╬я│я┌п╬
      п╟пЄя─п╣я│п╦, я┌п╬пІ п╨п╬пЄ пЇп╠п╦я─п╟п╡я│я▐, п╪п╬п╡я┤п╨п╦ п╨п╬п©я√я▌п╡п╟п╡ пҐп╣ п╡ я┌п╬п╧ п╠я√п╨, я√ п©я─п╦п╧п╪п╟я┤
      п╩п╦я┬п╟п╡я│я▐ пҐп╣пЇп╪я√пҐпҐп╦п╪ (#2485). }
    Arg1 := Argument;
    Arg2 := Arg1;
    Arg3 := Arg1;
    if Arg1 >= 0 then
      Arg2 := Tree^.Nodes[Arg1].NextSibling;
    if Arg2 >= 0 then
      Arg3 := Tree^.Nodes[Arg2].NextSibling;
    if (Arg1 < 0) or (Arg2 < 0) or (Arg3 < 0) or
       (Tree^.Nodes[Arg3].NextSibling >= 0) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    { п·п╠пЁп╬я─я┌п╨п╟ akExpression я┌я─п╦п╪п╟я■ пЄп╣я│п╦пЁпҐп╟я┌п╬я─ п╬я│я┌п╟пҐпҐя√п╪ пҐп╟я┴п╟пЄп╨п╬п╪: я┐ `Q^` я├п╣
      я│п╟п╪п╣ akDereferenceExpression, п╟ пҐп╣ я√п╪'я▐ Q. п▒я─п╟я┌п╦ FirstChild п╬пЇпҐп╟я┤п╟п╩п╬ п╠
      я┐пЇя▐я┌п╦ п╟пЄя─п╣я│я┐ пЇп╪я√пҐпҐп╬я≈-п╡п╨п╟пЇя√п╡пҐп╦п╨п╟ пЇп╟п╪я√я│я┌я▄ я│п╟п╪п╬я≈ п╟пЄя─п╣я│п╦. }
    if Tree^.Nodes[Arg1].Kind = akExpression then
      Arg1 := Tree^.Nodes[Arg1].LastChild;
    if Tree^.Nodes[Arg2].Kind = akExpression then
      Arg2 := Tree^.Nodes[Arg2].LastChild;
    ExpressionFor(Arg3, ttLongInt);      { п╨я√п╩я▄п╨я√я│я┌я▄ }
    Emit($50);                           { push rax }
    if UntypedPointerDeref(Arg1) then
      Expression(Tree^.Nodes[Arg1].FirstChild)
    else
      Designator(Arg1, ArgDesc, ArgWritable);   { пЄпІп╣я─п╣п╩п╬: п╟пЄя─п╣я│п╟ }
    if Failure <> ceNone then
      Exit;
    Emit($50);                           { push rax }
    if UntypedPointerDeref(Arg2) then
      Expression(Tree^.Nodes[Arg2].FirstChild)
    else
    begin
      Designator(Arg2, ArgDesc, ArgWritable);   { п©я─п╦пЇпҐп╟я┤п╣пҐпҐя▐: п╟пЄя─п╣я│п╟ }
      if Failure <> ceNone then
        Exit;
      { FPC п╬пЁп╬п╩п╬я┬я┐я■ `var dest`, я┌п╬пІ const-п©п╟я─п╟п╪п╣я┌я─ я┤п╦ я√пҐя┬п╦п╧ read-only
        пЄп╣я│п╦пЁпҐп╟я┌п╬я─ п©я─п╦п╧п╪п╟я┤п╣п╪ п╠я┐я┌п╦ пҐп╣ п╪п╬пІп╣. }
      if not ArgWritable then
      begin
        Fail(ceUnsupported, Arg2);
        Exit;
      end;
    end;
    if Failure <> ceNone then
      Exit;
    Emit3($48, $89, $C7);                { mov rdi, rax }
    Emit($5E);                           { pop rsi }
    Emit($59);                           { pop rcx }
    { memmove-я│п╣п╪п╟пҐя┌п╦п╨п╟: я▐п╨я┴п╬ п©я─п╦п╧п╪п╟я┤ п╩п╣пІп╦я┌я▄ п╡п╦я┴п╣ пЄпІп╣я─п╣п╩п╟ (rdi > rsi),
      пЄя√п╩я▐пҐп╨п╦ п╪п╬пІя┐я┌я▄ п©п╣я─п╣п╨я─п╦п╡п╟я┌п╦я│я▐, я√ п╨п╬п©я√я▌п╡п╟я┌п╦ я┌я─п╣п╠п╟ п╡я√пЄ п╨я√пҐя├я▐ пЄп╬ п©п╬я┤п╟я┌п╨я┐.
      п├пҐп╟п╨я┬п╣ п╠п╣пЇп©п╣я┤пҐп╣ пЇп╡п╦я┤п╟п╧пҐп╣ п╨п╬п©я√я▌п╡п╟пҐпҐя▐ п╡п©п╣я─п╣пЄ. }
    Emit3($48, $39, $F7);                { cmp rdi, rsi }
    BackwardJump := Jump($0F, $87);      { ja: rdi > rsi -> пҐп╟пЇп╟пЄ }
    Emit2($F3, $A4);                     { rep movsb - п╡п©п╣я─п╣пЄ }
    DoneJump := Jump($E9, 0);            { jmp done }
    Land(BackwardJump);
    Emit($48); Emit($8D); Emit($74); Emit($0E); Emit($FF);  { lea rsi, [rsi+rcx-1] }
    Emit($48); Emit($8D); Emit($7C); Emit($0F); Emit($FF);  { lea rdi, [rdi+rcx-1] }
    Emit($FD);                           { std }
    Emit2($F3, $A4);                     { rep movsb - пҐп╟пЇп╟пЄ }
    Emit($FC);                           { cld: DF п╪я┐я│п╦я┌я▄ п╩п╦я┬п╦я┌п╦я│я▐ 0 }
    Land(DoneJump);
  end
  else if NameIs(Callee, 'exit') then
  begin
    if TryDepth > 0 then
    begin
      { FPC п╡п╦п╨п╬пҐя┐я■ п╠п╩п╬п╨ "пҐп╟я─п╣я┬я┌я√" п©п╣я─п╣пЄ п╡п╦я┘п╬пЄп╬п╪; пҐп╟я┬п╟ п╨п╬пЄп╬пЁп╣пҐп╣я─п╟я├я√я▐ п©п╬п╨п╦
        пҐп╣ п╡п╪я√я■ я├я▄п╬пЁп╬, я┌п╬п╪я┐ п╪п╬п╡я┤п╨п╦ п©я─п╬п©я┐я│п╨п╟я┌п╦ п╠п╩п╬п╨ пҐп╣ п╠я┐пЄп╣п╪п╬. }
      Fail(ceUnsupported, Node);
      Exit;
    end;
    if Argument >= 0 then
    begin
      if (not InFunction) or (Tree^.Nodes[Argument].NextSibling >= 0) then
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
      { п═п╣пЇя┐п╩я▄я┌п╟я┌-пЇп╟п©п╦я│ п©п╬п╡п╣я─я┌п╟я■я┌я▄я│я▐ п©я─п╦я┘п╬п╡п╟пҐп╦п╪ п╡п╨п╟пЇя√п╡пҐп╦п╨п╬п╪, п╟ пҐп╣ я─п╣пЁя√я│я┌я─п╬п╪:
        Exit(G), пЄп╣ G я┌п╣пІ п©п╬п╡п╣я─я┌п╟я■ пЇп╟п©п╦я│, пҐп╣ п╪п╬пІпҐп╟ п╟пҐя√ п©я─п╬я┤п╦я┌п╟я┌п╦ п╡ rax, п╟пҐя√
        я│п╨п╬п©я√я▌п╡п╟я┌п╦ EmitStore. п÷п╣я─п╣пЄп╟я■п╪п╬ G п╟пЄя─п╣я│я┐ пҐп╟я┬п╬пЁп╬ я─п╣пЇя┐п╩я▄я┌п╟я┌я┐ - я┌п╟п╨
        я│п╟п╪п╬, я▐п╨ я├п╣ я─п╬п╠п╦я┌я▄ AssignGeneral. }
      ValueNode := Argument;
      while Tree^.Nodes[ValueNode].Kind = akExpression do
        ValueNode := Tree^.Nodes[ValueNode].LastChild;
      if Descs[Routines[Current].ResultDesc].Kind = dkRecord then
      begin
        { п▓п╦п╨п╩п╦п╨ п╠п╣пЇ пЄя┐пІп╬п╨ п©я─п╦я┘п╬пЄп╦я┌я▄ я▐п╨ akIdentifier, пЇ пЄя┐пІп╨п╟п╪п╦ - я▐п╨
          akCallExpression; я┐ п©п╣я─я┬п╬п╪я┐ я─п╟пЇя√ п╟я─пЁя┐п╪п╣пҐя┌я√п╡ пҐп╣п╪п╟я■. }
        Arg2 := -1;
        if (ValueNode >= 0) and
           (Tree^.Nodes[ValueNode].Kind = akCallExpression) then
        begin
          Arg1 := Tree^.Nodes[ValueNode].FirstChild;
          if Arg1 >= 0 then
            Arg2 := Tree^.Nodes[Arg1].NextSibling;
        end
        else if (ValueNode >= 0) and
                (Tree^.Nodes[ValueNode].Kind = akIdentifier) then
          Arg1 := ValueNode
        else
          Arg1 := -1;
        Routine := -1;
        if Arg1 >= 0 then
          Routine := CalledRoutine(Arg1);
        if (Routine >= 0) and Routines[Routine].ResultByRef then
        begin
          { п■п╩я▐ я─п╣пЇя┐п╩я▄я┌п╟я┌я┐-пЇп╟п©п╦я│я┐ п╬п╨я─п╣п╪п╬пЁп╬ я│п╩п╬я┌п╟ пҐп╣п╪п╟я■: п©я─п╦я┘п╬п╡п╟пҐп╦п╧ п╡п╨п╟пЇя√п╡пҐп╦п╨
            пҐп╟ п©я─п╦пЇпҐп╟я┤п╣пҐпҐя▐ п©я─п╦я┘п╬пЄп╦я┌я▄ пЄп╬пЄп╟я┌п╨п╬п╡п╦п╪ п╟я─пЁя┐п╪п╣пҐя┌п╬п╪, п╬пЄя─п╟пЇя┐ пЇп╟
            пЇп╡п╦я┤п╟п╧пҐп╦п╪п╦ (я┌п╟п╨ п╧п╬пЁп╬ я┤п╦я┌п╟я■ я√ FindSymbol, я√ EmitReturn). }
          EmitAddress(plReference, 16 + 8 * Routines[Current].ParameterCount, 0);
          Emit($50);                   { push п╟пЄя─п╣я│п╦ п©я─п╦пЇпҐп╟я┤п╣пҐпҐя▐ }
          ResultDestPending := True;
          Invoke(Routine, Arg2, ValueNode);
          if Failure <> ceNone then
            Exit;
        end
        else if IsDesignatorNode(ValueNode) then
        begin
          { Exit(T) пЄп╩я▐ пЇп╪я√пҐпҐп╬я≈-пЇп╟п©п╦я│я┐ - я┌п╣ я│п╟п╪п╣ я├я√п╩п╣ п╨п╬п©я√я▌п╡п╟пҐпҐя▐, я┴п╬ п╧
            R := T: пЄпІп╣я─п╣п╩п╬ я┤п╣я─п╣пЇ Designator, п©я─п╦пЇпҐп╟я┤п╣пҐпҐя▐ - п©я─п╦я┘п╬п╡п╟пҐп╦п╧
            п╡п╨п╟пЇя√п╡пҐп╦п╨ я─п╣пЇя┐п╩я▄я┌п╟я┌я┐. }
          EmitAddress(plReference, 16 + 8 * Routines[Current].ParameterCount, 0);
          Emit($50);                   { push п╟пЄя─п╣я│п╦ п©я─п╦пЇпҐп╟я┤п╣пҐпҐя▐ }
          Designator(ValueNode, ArgDesc, ArgWritable);
          if Failure <> ceNone then
            Exit;
          if ArgDesc <> Routines[Current].ResultDesc then
          begin
            Fail(ceTypeMismatch, ValueNode);
            Exit;
          end;
          Emit3($48, $89, $C6);        { mov rsi, rax: пЄпІп╣я─п╣п╩п╬ }
          Emit($5F);                   { pop rdi: п©я─п╦пЇпҐп╟я┤п╣пҐпҐя▐ }
          Emit($B9);                   { mov ecx, я─п╬пЇп╪я√я─ }
          EmitNumber(Descs[ArgDesc].Size, 4);
          Emit2($F3, $A4);             { rep movsb }
        end
        else
        begin
          Fail(ceTypeMismatch, Argument);
          Exit;
        end;
      end
      else if Descs[Routines[Current].ResultDesc].ShortStr and
              IsCopyCall(ValueNode) then
      begin
        { Exit(Copy(...)): я─п╣пЇя┐п╩я▄я┌п╟я┌-ShortString п©п╬п╡п╣я─я┌п╟я■я┌я▄я│я▐ п©я─п╦я┘п╬п╡п╟пҐп╦п╪
          п╡п╨п╟пЇя√п╡пҐп╦п╨п╬п╪, я┌п╬пІ Copy п©п╦я┬п╣ п©я─п╬я│я┌п╬ п╡ пҐя▄п╬пЁп╬. }
        EmitAddress(plReference, 16 + 8 * Routines[Current].ParameterCount, 0);
        EmitCopyToDest(ValueNode);
        if Failure <> ceNone then
          Exit;
      end
      else
      begin
        ExpressionForDesc(Argument, Routines[Current].ResultDesc);
        EmitStore(StoreType(Routines[Current].ResultDesc), plFrame, ResultSlot, 0);
      end;
    end;
    if Current >= 0 then
      EmitReturn
    else
    begin
      Emit2($31, $C0);
      EmitExit;
    end;
  end
  else if NameIs(Callee, 'inc') then
    IncDec(Node, Callee, Argument, False)
  else if NameIs(Callee, 'dec') then
    IncDec(Node, Callee, Argument, True)
  else if (NameIs(Callee, 'write') or NameIs(Callee, 'writeln')) and
          (CalledRoutine(Callee) < 0) then
    WriteStatement(Node, Callee, Argument)
  else
  begin
    Routine := IndirectRoutine(Callee);
    if Routine < 0 then
      Routine := CalledRoutine(Callee);
    if Routine < 0 then
      Fail(ceUnknownName, Node)
    else if Routines[Routine].ResultByRef then
    begin
      { Результат-запис (і ShortString) повертається прихованим вказівником
        на призначення. Коли виклик стоїть оператором, призначення немає -
        і підпрограма писала б за вказівником, якого ніхто не передав
        (звідси псування пам'яті й падіння). Місце під відкинутий
        результат беремо на стеку на час самого виклику. }
      Scratch := Descs[Routines[Routine].ResultDesc].Size;
      if Scratch < 1 then
        Scratch := 1;
      Emit3($48, $81, $EC);              { sub rsp, Scratch }
      EmitNumber(Scratch, 4);
      Emit3($48, $89, $E0);              { mov rax, rsp }
      Emit($50);                         { push адреси результату }
      ResultDestPending := True;
      Invoke(Routine, Argument, Node);
      if Failure = ceNone then
      begin
        Emit3($48, $81, $C4);            { add rsp, Scratch }
        EmitNumber(Scratch, 4);
      end;
    end
    else
      Invoke(Routine, Argument, Node);
  end;
end;

function BlankSymbol: TSymbol; forward;

{ п÷я─п╦я│п╡п╬я■пҐпҐя▐ п╪я√я│я├я▌, я┴п╬ пЇп╟пЄп╟пҐп╣ я√пҐпЄп╣п╨я│п╟п╪п╦, п©п╬п╩я▐п╪п╦ я┤п╦ п╡п╨п╟пЇя√п╡пҐп╦п╨п╬п╪. п■п╣я─п╣п╡п╬ пҐп╣
  пЇп╠п╣я─я√пЁп╟я■ п©п╬я─я▐пЄп╬п╨ я│п╣п╩п╣п╨я┌п╬я─я√п╡ п╩я√п╡п╬я─я┐я┤, я┌п╬п╪я┐ п╧пЄп╣п╪п╬ пЇп╟ я┌п╣п╨я│я┌п╬п╪. }
procedure AssignGeneral(Node: TAstNodeId; UseRoot: Boolean;
  const Root: TSymbol);
var
  First, Last, Cursor, ValueNode, Callee: TAstNodeId;
  Symbol: TSymbol;
  Lex: TLexer;
  Tok, Inner: TToken;
  E: TExpr;
  D, D2, Depth, Count, I, Routine, CastDesc: LongInt;
  Writable, Writable2, Done, AddressReady: Boolean;
  PoolOff, StrLen: LongInt;
begin
  First := Tree^.Nodes[Node].FirstChild;
  Last := Tree^.Nodes[Node].LastChild;
  Cursor := NextOf(First);
  AddressReady := False;
  CastDesc := -1;
  { п÷я─п╦п╡п╣пЄп╣пҐпҐя▐ я┌п╦п©я┐ п╡ я├я√п╩я√ п©я─п╦я│п╡п╬я■пҐпҐя▐: PByte(X)^ := v. PByte - я√п╪'я▐ я┌п╦п©я┐,
    п╟ пҐп╣ пЇп╪я√пҐпҐп╬я≈, я┌п╬пІ FindSymbol я┌я┐я┌ пҐп╣ пЁп╬пЄп╦я┌я▄я│я▐: п╟пЄя─п╣я│я┐ пЄп╟я■ п╡п╦я─п╟пЇ я┐
    пЄя┐пІп╨п╟я┘, п╟ я┌п╦п© я├я√п╩я√ - я┌п╣, пҐп╟ я┴п╬ п╡п╨п╟пЇя┐я■ я┌п╦п© п©я─п╦п╡п╣пЄп╣пҐпҐя▐. }
  if (not UseRoot) and (TokenAfter(First) = tkLParen) then
  begin
    CastDesc := CastPointerDesc(First);
    if CastDesc < 0 then
    begin
      Fail(ceUnknownName, First);
      Exit;
    end;
    if (Cursor < 0) or (Cursor = Last) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    { п░я─пЁя┐п╪п╣пҐя┌ п©я─п╦п╡п╣пЄп╣пҐпҐя▐ п╩п╣пІп╦я┌я▄ п©я√пЄ п╬п╠пЁп╬я─я┌п╨п╬я▌ akExpression; п©п╬п╡пҐп╦п╧ п╡п╦я─п╟пЇ -
      п╬я│я┌п╟пҐпҐя√п╧ пҐп╟я┴п╟пЄп╬п╨ п╬п╠пЁп╬я─я┌п╨п╦, п©п╣я─п╣пЄ пҐп╦п╪ п©п╟я─я│п╣я─ п╩п╦я┬п╟я■ п©я─п╬п╪я√пІпҐя√ п╡я┐пЇп╩п╦. }
    ValueNode := Cursor;
    if Tree^.Nodes[ValueNode].Kind = akExpression then
      ValueNode := Tree^.Nodes[ValueNode].LastChild;
    if ValueNode < 0 then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    E := Expression(ValueNode);
    if Failure <> ceNone then
      Exit;
    if not (E.Cls in [ecS, ecU, ecP]) then
    begin
      Fail(ceTypeMismatch, ValueNode);
      Exit;
    end;
    AddressReady := True;
  end;
  if AddressReady then
  begin
    Symbol := BlankSymbol;
    D := CastDesc;
    Writable := True;
  end
  else
  begin
    if UseRoot then
      Symbol := Root
    else if not FindSymbol(First, Symbol) then
    begin
      Fail(ceUnknownName, First);
      Exit;
    end;
    if Symbol.IsConst then
    begin
      Fail(ceTypeMismatch, First);
      Exit;
    end;
    EmitAddress(Symbol.Place, Symbol.Displacement, Symbol.Level);
    D := Symbol.Desc;
    Writable := not (Symbol.ReadOnly or
      IsLoopVariable(Symbol.Place, Symbol.Displacement));
  end;
  LexerInit(Lex, Text + Tree^.Nodes[First].EndOffset,
    TextLength - Tree^.Nodes[First].EndOffset);
  Done := False;
  while (not Done) and (Failure = ceNone) do
  begin
    Tok := LexerNext(Lex);
    case Tok.Kind of
      tkAssign:
        Done := True;
      tkLBracket:
        begin
          Depth := 1;
          Count := 1;
          repeat
            Inner := LexerNext(Lex);
            case Inner.Kind of
              tkLBracket, tkLParen: Inc(Depth);
              tkRBracket, tkRParen: Dec(Depth);
              tkComma: if Depth = 1 then Inc(Count);
              tkEof, tkInvalid: Fail(ceUnsupported, Node);
            end;
          until (Depth = 0) or (Failure <> ceNone);
          for I := 1 to Count do
            if Failure = ceNone then
            begin
              if (Cursor < 0) or (Cursor = Last) or
                 (Tree^.Nodes[Cursor].Kind <> akExpression) then
                Fail(ceUnsupported, Node)
              else
              begin
                StepIndex(D, Cursor);
                Cursor := NextOf(Cursor);
              end;
            end;
        end;
      tkDot:
        begin
          Inner := LexerNext(Lex);
          if (Inner.Kind <> tkIdentifier) or (Cursor < 0) or (Cursor = Last) or
             (Tree^.Nodes[Cursor].Kind <> akIdentifier) then
            Fail(ceUnsupported, Node)
          else
          begin
            StepField(D, Cursor);
            Cursor := NextOf(Cursor);
          end;
        end;
      tkLParen:
        if AddressReady then
        begin
          { п■я┐пІп╨п╦ п©я─п╦п╡п╣пЄп╣пҐпҐя▐ п╡пІп╣ п©п╬я─п╟я┘п╬п╡п╟пҐя√ я▐п╨ п╟пЄя─п╣я│п╟ я├я√п╩я√ - п╩п╦я┬п╟я■я┌я▄я│я▐
            п©я─п╬п©я┐я│я┌п╦я┌п╦ я≈я┘ я┐ я┌п╣п╨я│я┌я√, пҐп╣ пЁп╣пҐп╣я─я┐я▌я┤п╦ пҐя√я┤п╬пЁп╬ п╡пЄя─я┐пЁп╣. }
          Depth := 1;
          repeat
            Inner := LexerNext(Lex);
            case Inner.Kind of
              tkLParen, tkLBracket: Inc(Depth);
              tkRParen, tkRBracket: Dec(Depth);
              tkEof, tkInvalid: Fail(ceUnsupported, Node);
            end;
          until (Depth = 0) or (Failure <> ceNone);
          Cursor := NextOf(Cursor);
        end
        else
          Fail(ceUnsupported, Node);
      tkCaret:
        begin
          if AddressReady then
          begin
            { п░пЄя─п╣я│п╟ п╡пІп╣ п╡ rax: ^ п╩п╦я┬п╣ пЇпҐя√п╪п╟я■ п╬пЄп╦пҐ я─я√п╡п╣пҐя▄ п╡п╨п╟пЇя√п╡пҐп╦п╨п╟, п╠п╣пЇ
              пЇп╟п╡п╟пҐя┌п╟пІп╣пҐпҐя▐ пЇ п©п╟п╪'я▐я┌я√ (п╧п╬пЁп╬ пЇя─п╬п╠п╦п╡ п╠п╦ StepDeref). }
            if not IsPointerDesc(D) or (Descs[D].Target < 0) then
            begin
              Fail(ceTypeMismatch, Node);
              Exit;
            end;
            D := Descs[D].Target;
            AddressReady := False;
          end
          else
            StepDeref(D, Node);
          Writable := True;
        end;
    else
      Fail(ceUnsupported, Node);
    end;
  end;
  if Failure <> ceNone then
    Exit;
  { п÷я─п╦п╡п╣пЄп╣пҐпҐя▐ п╡ я├я√п╩я√ п╠п╣пЇ `^` (пҐп╟п©я─п╦п╨п╩п╟пЄ `PByte(X) := v`) п╩п╦я┬п╦п╩п╬ п╠ я┐ rax
    п╟пЄя─п╣я│я┐, я√ п╨п╬пЄ п©я√я┬п╬п╡ п╠п╦ я┐ пЇп╠п╣я─п╣пІп╣пҐпҐя▐ пЇп╟ п╟пЄя─п╣я│п╬я▌ пЇп╟п╪я√я│я┌я▄ п╡я√пЄп╪п╬п╡п╦.
    п║я▄п╬пЁп╬пЄпҐя√ я├п╣ пҐп╣пЄп╬я│я▐пІпҐп╬ - п©п╟я─я│п╣я─ я√пҐп╟п╨я┬п╣ п╠я┐пЄя┐я■ п╡я┐пЇп╬п╩ - п╟п╩п╣ пЇп╟п©п╬п╠я√пІпҐп╦п╨
    п╨п╬я┬я┌я┐я■ п╬пЄп╦пҐ я─я▐пЄп╬п╨ я√ п©я─п╦п╠п╦я─п╟я■ пЇп╟п╩п╣пІпҐя√я│я┌я▄ п╡я√пЄ я┤я┐пІп╬я≈ п©п╬п╡п╣пЄя√пҐп╨п╦. }
  if AddressReady then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  if (Cursor <> Last) or (D < 0) or not Writable then
  begin
    Fail(ceTypeMismatch, Node);
    Exit;
  end;
  if (Descs[D].Kind in [dkScalar, dkEnum, dkPointer, dkSet]) then
  begin
    Emit($50);                           { push rax: п╟пЄя─п╣я│п╟ }
    ExpressionForDesc(Last, D);
    Emit($59);                           { pop rcx }
    EmitStoreAtRcx(StoreType(D));
  end
  else
  begin
    { пія√п╩п╣ п╨п╬п©я√я▌п╡п╟пҐпҐя▐ пЇп╟п©п╦я│я┐ я┤п╦ п╪п╟я│п╦п╡я┐ я┌п╬пЁп╬ пІ я┌п╦п©я┐. }
    ValueNode := Last;
    while Tree^.Nodes[ValueNode].Kind = akExpression do
      ValueNode := Tree^.Nodes[ValueNode].LastChild;
    { ShortString п©я─п╦п╧п╪п╟я■ п╩я√я┌п╣я─п╟п╩: я│п©п╣я─я┬я┐ п╠п╟п╧я┌ пЄп╬п╡пІп╦пҐп╦, пЄп╟п╩я√ я│п╟п╪я√ п╠п╟п╧я┌п╦.
      п■п╬п╡пІп╦пҐп╟ - пЄп╬ 255 п╠п╟п╧я┌я√п╡, я▐п╨ я┐ FPC; пЄп╬п╡я┬п╦п╧ п╩я√я┌п╣я─п╟п╩ - п╡я√пЄп╪п╬п╡п╟. }
    if (ValueNode >= 0) and Descs[D].ShortStr and
       (Tree^.Nodes[ValueNode].Kind = akStringLiteral) then
    begin
      PoolOff := PoolAddLiteral(ValueNode);
      if Failure <> ceNone then
        Exit;
      StrLen := PoolLength - PoolOff - 1;
      if (StrLen < 0) or (StrLen > 255) then
      begin
        Fail(ceTooLarge, ValueNode);
        Exit;
      end;
      Emit3($48, $89, $C7);              { mov rdi, rax: п╟пЄя─п╣я│п╟ п©я─п╦пЇпҐп╟я┤п╣пҐпҐя▐ }
      Emit($C6); Emit($07); EmitNumber(StrLen, 1);  { mov byte [rdi], пЄп╬п╡пІп╦пҐп╟ }
      LoadPoolAddress(PoolOff, ValueNode);           { rax: п╠п╟п╧я┌п╦ п╩я√я┌п╣я─п╟п╩п╟ }
      Emit3($48, $89, $C6);              { mov rsi, rax }
      Emit3($48, $FF, $C7);              { inc rdi }
      Emit($B9); EmitNumber(StrLen, 4);  { mov ecx, пЄп╬п╡пІп╦пҐп╟ }
      Emit2($F3, $A4);                   { rep movsb }
      Exit;
    end;
    { ShortString п©я─п╦п╧п╪п╟я■ я√ Copy(...): п╟пЄя─п╣я│п╟ п©я─п╦пЇпҐп╟я┤п╣пҐпҐя▐ п╡пІп╣ п╡ rax, я┌п╬пІ
      Copy п©п╦я┬п╣ п©я─я▐п╪п╬ п╡ пҐп╣я≈. }
    { п║п╦п╪п╡п╬п╩я▄пҐп╦п╧ п╩я√я┌п╣я─п╟п╩ ('a' п╟п╠п╬ #97) я┐ ShortString - я├п╣ я─я▐пЄп╬п╨ пЇ п╬пЄпҐп╬пЁп╬
      я│п╦п╪п╡п╬п╩п╟, я▐п╨ я┐ FPC: пЄп╬п╡пІп╦пҐп╟ 1 я√ я│п╟п╪ п╠п╟п╧я┌. п▒п╣пЇ я├я▄п╬пЁп╬ я│я┌п╟п╩п╟ п╩п╦я┬п╟п╩п╟я│я▄
      я┌п╦п©я┐ Char, я√ п©я─п╦я│п╡п╬я■пҐпҐя▐ п╡я√пЄп╪п╬п╡п╩я▐п╩п╬ пЇ "я┌п╦п©п╦ пҐп╣ пЇп╠я√пЁп╟я▌я┌я▄я│я▐". }
    if (ValueNode >= 0) and Descs[D].ShortStr and
       (Tree^.Nodes[ValueNode].Kind = akCharacterLiteral) then
    begin
      Emit3($48, $89, $C7);              { mov rdi, rax: п╟пЄя─п╣я│п╟ п©я─п╦пЇпҐп╟я┤п╣пҐпҐя▐ }
      Emit($C6); Emit($07); EmitNumber(1, 1);            { mov byte [rdi], 1 }
      Emit($C6); Emit($47); Emit($01);
      EmitNumber(Tree^.Nodes[ValueNode].Value, 1);   { mov byte [rdi+1], п╠п╟п╧я┌ }
      Exit;
    end;
    if (ValueNode >= 0) and Descs[D].ShortStr and IsCopyCall(ValueNode) then
    begin
      EmitCopyToDest(ValueNode);
      Exit;
    end;
    if not IsDesignatorNode(ValueNode) then
    begin
      { п═п╣пЇя┐п╩я▄я┌п╟я┌-пЇп╟п©п╦я│ я√пЇ п╡п╦п╨п╩п╦п╨я┐: п╟пЄя─п╣я│п╟ п©я─п╦пЇпҐп╟я┤п╣пҐпҐя▐ п╡пІп╣ п╡ rax.
        п п╩п╟пЄп╣п╪п╬ я≈я≈ п©я─п╦я┘п╬п╡п╟пҐп╦п╪ п╟я─пЁя┐п╪п╣пҐя┌п╬п╪ я√ пҐп╣ п╨п╬п©я√я▌я■п╪п╬ пҐя√я┤п╬пЁп╬ -
        п©я√пЄп©я─п╬пЁя─п╟п╪п╟ п©п╦я┬п╣ п©я─п╬я│я┌п╬ п╡ п©я─п╦пЇпҐп╟я┤п╣пҐпҐя▐. п▓п╦п╨п╩п╦п╨ п╠п╣пЇ пЄя┐пІп╬п╨
        п©я─п╦я┘п╬пЄп╦я┌я▄ я▐п╨ akIdentifier: п╟я─пЁя┐п╪п╣пҐя┌я√п╡ я┌п╬пЄя√ пҐп╣п╪п╟я■. }
      Callee := -1;
      if Tree^.Nodes[ValueNode].Kind = akCallExpression then
        Callee := Tree^.Nodes[ValueNode].FirstChild
      else if Tree^.Nodes[ValueNode].Kind = akIdentifier then
        Callee := ValueNode;
      if Callee >= 0 then
      begin
        Routine := CalledRoutine(Callee);
        if (Routine >= 0) and Routines[Routine].ResultByRef then
        begin
          Emit($50);                     { push п╟пЄя─п╣я│п╦ п©я─п╦пЇпҐп╟я┤п╣пҐпҐя▐ }
          ResultDestPending := True;
          if Tree^.Nodes[ValueNode].Kind = akCallExpression then
            Invoke(Routine, Tree^.Nodes[Callee].NextSibling, ValueNode)
          else
            Invoke(Routine, -1, ValueNode);
          Exit;
        end;
      end;
      Fail(ceTypeMismatch, ValueNode);
      Exit;
    end;
    Emit($50);
    Designator(ValueNode, D2, Writable2);
    if (Failure = ceNone) and (D2 <> D) then
      Fail(ceTypeMismatch, ValueNode);
    if Failure <> ceNone then
      Exit;
    Emit3($48, $89, $C6);                { mov rsi, rax }
    Emit($5F);                           { pop rdi }
    Emit($B9);                           { mov ecx, я─п╬пЇп╪я√я─ }
    EmitNumber(Descs[D].Size, 4);
    Emit2($F3, $A4);                     { rep movsb }
  end;
end;

procedure Assignment(Node: TAstNodeId);
var
  First: TAstNodeId;
  Symbol: TSymbol;
  Offset, Length: LongInt;
begin
  First := Tree^.Nodes[Node].FirstChild;
  Symbol := BlankSymbol;
  if QualifiedTarget(Node, Symbol) then
  begin
    { `п°п╬пЄя┐п╩я▄.п├п╪'я▐ := пЇпҐп╟я┤п╣пҐпҐя▐` - я┌п╟ я│п╟п╪п╟ я│п╨п╟п╩я▐я─пҐп╟ пЇп╪я√пҐпҐп╟, п╩п╦я┬п╣ пҐп╟пЇп╡п╟пҐп╟
      я▐п╡пҐп╬ я─п╟пЇп╬п╪ я√пЇ п╪п╬пЄя┐п╩п╣п╪. }
    if Symbol.IsConst or Symbol.ReadOnly then
      Fail(ceTypeMismatch, First)
    else if IsEnumerationDesc(Symbol.Desc) or IsSetDesc(Symbol.Desc) then
      ExpressionForDesc(Tree^.Nodes[Node].LastChild, Symbol.Desc)
    else
      ExpressionFor(Tree^.Nodes[Node].LastChild, Symbol.TypeId);
    if Failure = ceNone then
      StoreTo(Symbol);
    Exit;
  end;
  if TokenAfter(First) <> tkAssign then
  begin
    AssignGeneral(Node, False, Symbol);
    Exit;
  end;
  if not FindSymbol(First, Symbol) then
  begin
    { п├п╪'я▐ я│п╟п╪п╬я≈ я└я┐пҐп╨я├я√я≈ п╩я√п╡п╬я─я┐я┤ - я├п╣ я≈я≈ я─п╣пЇя┐п╩я▄я┌п╟я┌. }
    NameSpan(First, Offset, Length);
    if InFunction and SameName(Routines[Current].Offset,
      Routines[Current].Length, Offset, Length) and
      (Routines[Current].ResultDesc > 0) then
    begin
      Symbol := BlankSymbol;
      Symbol.Place := plFrame;
      Symbol.Displacement := ResultSlot;
      Symbol.TypeId := ScalarOf(Routines[Current].ResultDesc);
      Symbol.Desc := Routines[Current].ResultDesc;
    end
    else
    begin
      Fail(ceUnknownName, First);
      Exit;
    end;
  end;
  if Symbol.TypeId = ttNone then
    AssignGeneral(Node, True, Symbol)
  else if Symbol.IsConst or Symbol.ReadOnly or
     IsLoopVariable(Symbol.Place, Symbol.Displacement) then
    Fail(ceTypeMismatch, First)
  else
  begin
    { п÷п╣я─п╣п╩я√п╨ я√ п╪пҐп╬пІп╦пҐп╟ п╪п╟я▌я┌я▄ п╡п╩п╟я│пҐп╦п╧ пЄп╣я│п╨я─п╦п©я┌п╬я─: п©п╣я─п╣п╡я√я─я▐я┌п╦ п©я─п╦я│п╡п╬я■пҐпҐя▐
      я┌я─п╣п╠п╟ пЇп╟ пҐп╦п╪, п╟ пҐп╣ пЇп╟ я│п╨п╟п╩я▐я─пҐп╦п╪ TypeId, я√пҐп╟п╨я┬п╣ `S := T` пЄп╩я▐ п╪пҐп╬пІп╦пҐ
      п╡п╦пЁп╩я▐пЄп╟я■ я▐п╨ "п╪пҐп╬пІп╦пҐп╟ п╡ LongWord" я√ п╡я√пЄп╪п╬п╡п╩я▐я■. }
    if IsEnumerationDesc(Symbol.Desc) or IsSetDesc(Symbol.Desc) then
      ExpressionForDesc(Tree^.Nodes[Node].LastChild, Symbol.Desc)
    else
      ExpressionFor(Tree^.Nodes[Node].LastChild, Symbol.TypeId);
    StoreTo(Symbol);
  end;
end;

{ п·п╠п╩я√п╨ п╡п╨п╩п╟пЄп╣пҐп╦я┘ я├п╦п╨п╩я√п╡ пЄп╩я▐ break/continue. п²п╟ п╨п╬пІп╣пҐ я├п╦п╨п╩ я┌я─п╦п╪п╟я■п╪п╬ п╟пЄя─п╣я│я┐
  п©п╬я┤п╟я┌п╨я┐ пҐп╟я│я┌я┐п©пҐп╬я≈ я√я┌п╣я─п╟я├я√я≈ я┌п╟ п╪п╣пІя┐ п╡ я│п©я√п╩я▄пҐп╬п╪я┐ я│п©п╦я│п╨я┐ я│я┌я─п╦п╠п╨я√п╡ п╡п╦я┘п╬пЄя┐:
  break пҐп╣ пЇпҐп╟я■, пЄп╣ пЇп╟п╨я√пҐя┤я┐я■я┌я▄я│я▐ п╧п╬пЁп╬ я├п╦п╨п╩, я┌п╬пІ я┐я│я√ п╧п╬пЁп╬ я│я┌я─п╦п╠п╨п╦ п©п╟я┌я┤п╟я┌я▄я│я▐
  п╬пЄпҐп╦п╪ п╪п╟я┘п╬п╪ я┐ LeaveLoop, п╨п╬п╩п╦ я├п╦п╨п╩ я┐пІп╣ пЄп╬пЁп╣пҐп╣я─п╬п╡п╟пҐп╦п╧. }
procedure EnterLoop(ContinueAt: LongInt);
begin
  ContinueTarget[LoopNest] := ContinueAt;
  BreakStart[LoopNest] := BreakCount;
  ContinueStart[LoopNest] := ContinueCount;
  Inc(LoopNest);
end;

{ Patch continue-я│я┌я─п╦п╠п╨я√п╡ пҐп╟ п©п╬я┌п╬я┤пҐя┐ п╟пЄя─п╣я│я┐: п╡п╦п╨п╩п╦п╨п╟я■я┌я▄я│я▐ я┌п╟п╪, пЄп╣ п©п╬я┤п╦пҐп╟я■я┌я▄я│я▐
  пҐп╟я│я┌я┐п©пҐп╟ я√я┌п╣я─п╟я├я√я▐, п╨п╬п╩п╦ я├я▐ п╟пЄя─п╣я│п╟ п╡пІп╣ п╡я√пЄп╬п╪п╟. }
procedure LandContinues;
var
  I: LongInt;
begin
  for I := ContinueStart[LoopNest - 1] to ContinueCount - 1 do
    Land(ContinueJumps[I]);
  ContinueCount := ContinueStart[LoopNest - 1];
end;

procedure LeaveLoop;
var
  I: LongInt;
begin
  Dec(LoopNest);
  for I := BreakStart[LoopNest] to BreakCount - 1 do
    Land(BreakJumps[I]);
  BreakCount := BreakStart[LoopNest];
  ContinueCount := ContinueStart[LoopNest];
end;

procedure ForStatement(Node: TAstNodeId);
var
  Variable, StartNode, EndNode, Body: TAstNodeId;
  Symbol: TSymbol;
  Descending: Boolean;
  E, B: TExpr;
  Head, Skip, Done: LongInt;
  Unsigned: Boolean;
begin
  Variable := Tree^.Nodes[Node].FirstChild;
  StartNode := Tree^.Nodes[Variable].NextSibling;
  EndNode := Tree^.Nodes[StartNode].NextSibling;
  Body := Tree^.Nodes[EndNode].NextSibling;
  if (Body < 0) or (Tree^.Nodes[Body].NextSibling >= 0) or
     (Tree^.Nodes[Variable].Kind <> akIdentifier) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  if not FindSymbol(Variable, Symbol) then
  begin
    Fail(ceUnknownName, Variable);
    Exit;
  end;
  { п⌡я√я┤п╦п╩я▄пҐп╦п╨ - я├я√п╩п╟ пЇп╪я√пҐпҐп╟. п°я√я│я├п╣ пҐп╣ п╪п╟я■ пЇпҐп╟я┤п╣пҐпҐя▐: пЁп╩п╬п╠п╟п╩я▄пҐп╟ пЇп╪я√пҐпҐп╟ п╡
    п©я√пЄп©я─п╬пЁя─п╟п╪я√ п╟пЄя─п╣я│я┐я■я┌я▄я│я▐ я┌п╟п╨ я│п╟п╪п╬, я▐п╨ я┐ п©я─п╬пЁя─п╟п╪я√ (п╠п╟пЇп╟ п╡ r15, я≈я≈ пЇп╠п╣я─я√пЁп╟я■
    п╨п╬пІп╣пҐ п╡п╦п╨п╩п╦п╨), я┌п╬пІ `for I := ...` пҐп╟пЄ пЁп╩п╬п╠п╟п╩я▄пҐп╬я▌ `I` я┐ п©я─п╬я├п╣пЄя┐я─я√ - я┌п╣ я│п╟п╪п╣,
    я┴п╬ п╩п╬п╨п╟п╩я▄пҐп╟. п═п╟пҐя√я┬п╣ я┌я┐я┌ я│я┌п╬я▐п╩п╟ пЇп╟п╠п╬я─п╬пҐп╟ "п╡ п©я√пЄп©я─п╬пЁя─п╟п╪я√ п╩п╦я┬п╣ п╩п╬п╨п╟п╩я▄пҐп╟":
    п╡п╬пҐп╟ п╩п╦я┬п╦п╩п╟я│я▐ п╡я√пЄ п©п╣я─я┬п╬пЁп╬ п╨я─п╬п╨я┐ п╨п╬пЄп╬пЁп╣пҐп╣я─п╟я├я√я≈, п╨п╬п╩п╦ пЁп╩п╬п╠п╟п╩я▄пҐя√ пЇп╪я√пҐпҐя√
    пЇ п©я√пЄп©я─п╬пЁя─п╟п╪ я┴п╣ пҐп╣ я┤п╦я┌п╟п╩п╦я│я▐, я√ я┌я─п╦п╪п╟п╩п╟ я│п╟п╪п╬пЇп╠я√я─ пЄя─п╟п╧п╡п╣я─п╟ (WriteAst). }
  if Symbol.IsConst or Symbol.ReadOnly or (Symbol.Place = plReference) or
     (Symbol.Place = plStatic) or
     not IsInteger(Symbol.TypeId) or IsLoopVariable(Symbol.Place,
       Symbol.Displacement) or (LoopCount >= MaxLoops) then
  begin
    Fail(ceUnsupported, Variable);
    Exit;
  end;
  Descending := TokenAfter(StartNode) = tkDownto;
  if (not Descending) and (TokenAfter(StartNode) <> tkTo) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  Unsigned := Symbol.TypeId = ttQWord;

  ExpressionForDesc(StartNode, Symbol.Desc);
  StoreTo(Symbol);
  E := Expression(EndNode);
  if Failure <> ceNone then
    Exit;
  B := ExprOfDesc(Symbol.Desc);
  { п°п╣пІя┐ п©п╣я─п╣я┌п╡п╬я─я▌я■ я┐ я┌п╦п© п╩я√я┤п╦п╩я▄пҐп╦п╨п╟ п╩п╦я┬п╣ п©п╣я─п╣п╡я√я─п╣пҐп╦п╧ п╡п╦п©п╟пЄп╬п╨. }
  if not AssignableDesc(Symbol.Desc, E) or
     (not IsEnumerationDesc(Symbol.Desc) and
       (not E.IsConst and ((E.Cls = ecU) <> Unsigned) and
        not (E.Cls = ecS))) or
     (not IsEnumerationDesc(Symbol.Desc) and not E.IsConst and
       (E.Bits > B.Bits)) or
     (not IsEnumerationDesc(Symbol.Desc) and not E.IsConst and
       (E.Bits = B.Bits) and (E.Narrow <> B.Narrow)) then
  begin
    Fail(ceTypeMismatch, EndNode);
    Exit;
  end;
  Emit($50);                             { push rax: п╪п╣пІп╟ }

  Loops[LoopCount].Place := Symbol.Place;
  Loops[LoopCount].Displacement := Symbol.Displacement;
  Inc(LoopCount);
  EnterLoop(-1);

  Head := Size;
  EmitLoad(Symbol.TypeId, Symbol.Place, Symbol.Displacement, Symbol.Level);
  Emit4($48, $3B, $04, $24);             { cmp rax, [rsp] }
  if Unsigned then
  begin
    if Descending then Skip := Jump($0F, $82)   { jb }
    else Skip := Jump($0F, $87);            { ja }
  end
  else
  begin
    if Descending then Skip := Jump($0F, $8C)   { jl }
    else Skip := Jump($0F, $8F);            { jg }
  end;
  Statement(Body);
  { continue я┐ for п©п╣я─п╣я┘п╬пЄп╦я┌я▄ пЄп╬ п╨я─п╬п╨я┐ п╩я√я┤п╦п╩я▄пҐп╦п╨п╟, п╟ пҐп╣ пЄп╬ п©п╣я─п╣п╡я√я─п╨п╦ я┐п╪п╬п╡п╦. }
  LandContinues;
  { п÷я√я│п╩я▐ п╬я│я┌п╟пҐпҐя▄п╬я≈ я√я┌п╣я─п╟я├я√я≈ п╩я√я┤п╦п╩я▄пҐп╦п╨ пҐп╣ п╪я√пҐя▐я■п╪п╬: я√пҐп╟п╨я┬п╣ Byte п©п╣я─п╣п©п╬п╡пҐп╦п╡я│я▐ п╠. }
  EmitLoad(Symbol.TypeId, Symbol.Place, Symbol.Displacement, Symbol.Level);
  Emit4($48, $3B, $04, $24);
  Done := Jump($0F, $84);                { je }
  if Descending then
    Emit4($48, $83, $E8, $01)            { sub rax, 1 }
  else
    Emit4($48, $83, $C0, $01);           { add rax, 1 }
  StoreTo(Symbol);
  JumpBack($E9, 0, Head);
  Land(Skip);
  Land(Done);
  { break п╡п╦я┘п╬пЄп╦я┌я▄ пЄп╬ пЇпҐя▐я┌я┌я▐ п╪п╣пІя√ пЇя√ я│я┌п╣п╨п╟, я┌п╬п╪я┐ п©п╟я┌я┤п╦п╪п╬ п╧п╬пЁп╬ я│п╟п╪п╣ я┌я┐я┌. }
  LeaveLoop;
  Emit4($48, $83, $C4, $08);             { add rsp, 8 }
  Dec(LoopCount);
end;

procedure CaseStatement(Node: TAstNodeId);
var
  Selector, Arm, Lab, Upper, Stmt, Child: TAstNodeId;
  E, A, B: TExpr;
  BodyJumps: array[0..MaxCaseLabels - 1] of LongInt;
  EndJumps: array[0..MaxCaseLabels - 1] of LongInt;
  Low, High: array[0..MaxCaseLabels - 1] of Int64;
  BodyCount, EndCount, LabelCount, I, NextArm, SkipRange: LongInt;
  Cls: TClass;
begin
  Selector := Tree^.Nodes[Node].FirstChild;
  E := Expression(Selector);
  if Failure <> ceNone then
    Exit;
  if (E.Cls = ecU) and not IsEnumerationDesc(E.Desc) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  Cls := E.Cls;
  Emit($50);                             { push rax: я│п╣п╩п╣п╨я┌п╬я─ }
  EndCount := 0;
  LabelCount := 0;
  Arm := Tree^.Nodes[Selector].NextSibling;
  while (Arm >= 0) and (Tree^.Nodes[Arm].Kind = akCaseArm) and
        (Failure = ceNone) do
  begin
    BodyCount := 0;
    Stmt := Tree^.Nodes[Arm].LastChild;
    Lab := Tree^.Nodes[Arm].FirstChild;
    while (Lab >= 0) and (Lab <> Stmt) and (Failure = ceNone) do
    begin
      if (not TryConst(Lab, A)) or (A.Cls <> Cls) or
         (IsEnumerationDesc(E.Desc) and (A.Desc <> E.Desc)) or
         (not IsEnumerationDesc(E.Desc) and IsEnumerationDesc(A.Desc)) then
      begin
        Fail(ceTypeMismatch, Lab);
        Break;
      end;
      Upper := -1;
      B := A;
      if TokenAfter(Lab) = tkRange then
      begin
        Upper := Tree^.Nodes[Lab].NextSibling;
        if (Upper < 0) or (Upper = Stmt) or not TryConst(Upper, B) or
           (B.Cls <> Cls) or (B.Value < A.Value) or
           (IsEnumerationDesc(E.Desc) and (B.Desc <> E.Desc)) or
           (not IsEnumerationDesc(E.Desc) and IsEnumerationDesc(B.Desc)) then
        begin
          Fail(ceTypeMismatch, Lab);
          Break;
        end;
      end;
      if (E.TypeId <> ttNone) and ((A.Value < TypeMin(E.TypeId)) or
         (B.Value > TypeMax(E.TypeId))) then
      begin
        Fail(ceNumberRange, Lab);
        Break;
      end;
      for I := 0 to LabelCount - 1 do
        if (A.Value <= High[I]) and (B.Value >= Low[I]) then
          Fail(ceDuplicateName, Lab);
      if (LabelCount >= MaxCaseLabels) or (BodyCount >= MaxCaseLabels) then
        Fail(ceTooLarge, Lab);
      if Failure <> ceNone then
        Break;
      Low[LabelCount] := A.Value;
      High[LabelCount] := B.Value;
      Inc(LabelCount);

      Emit4($48, $8B, $04, $24);         { mov rax, [rsp] }
      LoadImmediate(1, A.Value);         { mov rcx, lo }
      Emit3($48, $39, $C8);              { cmp rax, rcx }
      if Upper < 0 then
      begin
        BodyJumps[BodyCount] := Jump($0F, $84);      { je }
        Inc(BodyCount);
      end
      else
      begin
        SkipRange := Jump($0F, $8C);                 { jl }
        LoadImmediate(1, B.Value);
        Emit3($48, $39, $C8);
        BodyJumps[BodyCount] := Jump($0F, $8E);      { jle }
        Inc(BodyCount);
        Land(SkipRange);
      end;
      if Upper >= 0 then
        Lab := Tree^.Nodes[Upper].NextSibling
      else
        Lab := Tree^.Nodes[Lab].NextSibling;
    end;
    if Failure <> ceNone then
      Exit;
    NextArm := Jump($E9, 0);
    for I := 0 to BodyCount - 1 do
      Land(BodyJumps[I]);
    Emit4($48, $83, $C4, $08);           { add rsp, 8 }
    Statement(Stmt);
    if EndCount >= MaxCaseLabels then
    begin
      Fail(ceTooLarge, Arm);
      Exit;
    end;
    EndJumps[EndCount] := Jump($E9, 0);
    Inc(EndCount);
    Land(NextArm);
    Arm := Tree^.Nodes[Arm].NextSibling;
  end;
  if Failure <> ceNone then
    Exit;
  { п═п╣я┬я┌п╟ пЄя√я┌п╣п╧ - п╬п©п╣я─п╟я┌п╬я─п╦ пЁя√п╩п╨п╦ else. }
  Emit4($48, $83, $C4, $08);
  Child := Arm;
  while (Child >= 0) and (Failure = ceNone) do
  begin
    Statement(Child);
    Child := Tree^.Nodes[Child].NextSibling;
  end;
  for I := 0 to EndCount - 1 do
    Land(EndJumps[I]);
end;

{ ---------- п╡п╠я┐пЄп╬п╡п╟пҐп╦п╧ п╟я│п╣п╪п╠п╩п╣я─ (Intel, п╡я┐пЇя▄п╨п╦п╧ п©я─п╬я└я√п╩я▄) ---------- }

const
  AsmRegs64: array[0..15] of PChar = ('rax', 'rcx', 'rdx', 'rbx', 'rsp', 'rbp',
    'rsi', 'rdi', 'r8', 'r9', 'r10', 'r11', 'r12', 'r13', 'r14', 'r15');
  AsmRegs32: array[0..15] of PChar = ('eax', 'ecx', 'edx', 'ebx', 'esp', 'ebp',
    'esi', 'edi', 'r8d', 'r9d', 'r10d', 'r11d', 'r12d', 'r13d', 'r14d', 'r15d');
  AsmRegs16: array[0..15] of PChar = ('ax', 'cx', 'dx', 'bx', 'sp', 'bp', 'si',
    'di', 'r8w', 'r9w', 'r10w', 'r11w', 'r12w', 'r13w', 'r14w', 'r15w');
  AsmRegs8: array[0..15] of PChar = ('al', 'cl', 'dl', 'bl', 'spl', 'bpl',
    'sil', 'dil', 'r8b', 'r9b', 'r10b', 'r11b', 'r12b', 'r13b', 'r14b', 'r15b');
  MaxAsmLabels = 32;
  MaxAsmFixups = 64;

type
  TAsmOperandKind = (aoNone, aoRegister, aoImmediate, aoVariable,
    aoMemReg, aoMemVar, aoMemRoutine);

  TAsmOperand = record
    Kind: TAsmOperandKind;
    Reg, Bits: LongInt;
    Value: QWord;
    Negative: Boolean;
    Routine: LongInt;
    { п÷п╟п╪'я▐я┌я▄ [Base + Index*Scale + Disp]: Base я┐ Reg, Index = -1, п╨п╬п╩п╦ пҐп╣п╪п╟. }
    Index, Scale: LongInt;
    Disp: Int64;
    Symbol: TSymbol;
  end;

function AsmRegister(Offset, Length: LongInt; out Index, Bits: LongInt): Boolean;
var
  I: LongInt;
begin
  AsmRegister := True;
  for I := 0 to 15 do
  begin
    if WordIs(Offset, Length, AsmRegs64[I]) then begin Index := I; Bits := 64; Exit; end;
    if WordIs(Offset, Length, AsmRegs32[I]) then begin Index := I; Bits := 32; Exit; end;
    if WordIs(Offset, Length, AsmRegs16[I]) then begin Index := I; Bits := 16; Exit; end;
    if WordIs(Offset, Length, AsmRegs8[I]) then begin Index := I; Bits := 8; Exit; end;
  end;
  AsmRegister := False;
end;

procedure AsmRex(Wide: Boolean; R, B: LongInt; Force: Boolean);
var
  Value: Byte;
begin
  Value := $40 or ((R shr 3) and 1) shl 2 or ((B shr 3) and 1);
  if Wide then
    Value := Value or 8;
  if (Value <> $40) or Force then
    Emit(Value);
end;

{ spl, bpl, sil, dil п╠п╣пЇ REX я┤п╦я┌п╟п╩п╦я│я▐ п╠ я▐п╨ ah..bh. }
function AsmNeedsRex(Bits, Reg: LongInt): Boolean;
begin
  AsmNeedsRex := (Bits = 8) and (Reg >= 4) and (Reg <= 7);
end;

procedure AsmStatement(Node: TAstNodeId; NoFrame: Boolean);
var
  Lex: TLexer;
  Tok, Next: TToken;
  Base: LongInt;
  LabelOffset, LabelLength, LabelPosition: array[0..MaxAsmLabels - 1] of LongInt;
  LabelCount: LongInt;
  FixLabel, FixPosition: array[0..MaxAsmFixups - 1] of LongInt;
  FixCount: LongInt;
  A, B: TAsmOperand;
  I, Index: LongInt;
  Done: Boolean;

  function TokOffset(const T: TToken): LongInt;
  begin
    TokOffset := Base + T.Offset;
  end;

  function Mnemonic(const T: TToken; Spelling: PChar): Boolean;
  begin
    Mnemonic := WordIs(TokOffset(T), T.Length, Spelling);
  end;

  function FindLabel(Offset, Length: LongInt): LongInt;
  var
    K: LongInt;
  begin
    for K := 0 to LabelCount - 1 do
      if SameName(PtrInt(Text) + LabelOffset[K], LabelLength[K], Offset,
        Length) then
        Exit(K);
    FindLabel := -1;
  end;

  { [reg + reg*scale + пЇя│я┐п╡], [п≈п╪я√пҐпҐп╟ + пЇя│я┐п╡], [rip + п≈п╪я√пҐпҐп╟], [rip + п÷я√пЄп©я─п╬пЁя─п╟п╪п╟].
    п≈п╪я√пҐпҐя√ п╟пЄя─п╣я│я┐я▌я┌я▄я│я▐ я┤п╣я─п╣пЇ r15 я┤п╦ rbp, я┌п╬пІ rip-я└п╬я─п╪п╟ пЄп╩я▐ пҐп╦я┘ - я┌п╟ я│п╟п╪п╟ п╟пЄя─п╣я│п╟. }
  procedure ReadMemory(var Op: TAsmOperand);
  var
    T, NameTok: TToken;
    Slot, Reg, Bits, Sign: LongInt;
    Found: TSymbol;
    Rip, HasName, Done: Boolean;
    Base: LongInt;
  begin
    Rip := False;
    HasName := False;
    Done := False;
    Sign := 1;
    Base := -1;
    T := LexerNext(Lex);
    repeat
      if T.Kind = tkInteger then
      begin
        Op.Disp := Op.Disp + Sign * Int64(T.NumberValue);
        T := LexerNext(Lex);
      end
      else if T.Kind = tkIdentifier then
      begin
        if Mnemonic(T, 'rip') then
        begin
          Rip := True;
          T := LexerNext(Lex);
        end
        else if AsmRegister(TokOffset(T), T.Length, Reg, Bits) then
        begin
          if (Bits <> 64) or (Sign < 0) then
          begin
            Fail(ceUnsupported, Node);
            Exit;
          end;
          T := LexerNext(Lex);
          if T.Kind = tkStar then
          begin
            T := LexerNext(Lex);
            if (T.Kind <> tkInteger) or
               not ((T.NumberValue = 1) or (T.NumberValue = 2) or
                    (T.NumberValue = 4) or (T.NumberValue = 8)) or
               (Op.Index >= 0) or (Reg = 4) then
            begin
              Fail(ceUnsupported, Node);
              Exit;
            end;
            Op.Index := Reg;
            Op.Scale := T.NumberValue;
            T := LexerNext(Lex);
          end
          else if Base < 0 then
            Base := Reg
          else if (Op.Index < 0) and (Reg <> 4) then
          begin
            Op.Index := Reg;
            Op.Scale := 1;
          end
          else
          begin
            Fail(ceUnsupported, Node);
            Exit;
          end;
        end
        else
        begin
          if HasName then
          begin
            Fail(ceUnsupported, Node);
            Exit;
          end;
          HasName := True;
          NameTok := T;
          T := LexerNext(Lex);
        end;
      end
      else
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
      if T.Kind = tkRBracket then
        Done := True
      else if T.Kind = tkPlus then
      begin
        Sign := 1;
        T := LexerNext(Lex);
      end
      else if T.Kind = tkMinus then
      begin
        Sign := -1;
        T := LexerNext(Lex);
      end
      else
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
    until Done;
    if HasName then
    begin
      if (Base >= 0) or (Op.Index >= 0) then
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
      Slot := FindLocal(TokOffset(NameTok), NameTok.Length);
      if Slot >= 0 then
        Found := Locals[Slot]
      else
      begin
        Slot := FindGlobal(TokOffset(NameTok), NameTok.Length);
        if Slot >= 0 then
          Found := Globals[Slot];
      end;
      if (Slot >= 0) and not Found.IsConst and (Found.Place <> plReference) then
      begin
        Op.Kind := aoMemVar;
        Op.Symbol := Found;
      end
      else
      begin
        Op.Routine := FindRoutine(TokOffset(NameTok), NameTok.Length);
        if (Op.Routine >= 0) and Rip and (Op.Disp = 0) then
          Op.Kind := aoMemRoutine
        else
          Fail(ceUnknownName, Node);
      end;
    end
    else if Base >= 0 then
    begin
      Op.Kind := aoMemReg;
      Op.Reg := Base;
    end
    else
      Fail(ceUnsupported, Node);
  end;

  procedure ReadOperand(out Op: TAsmOperand);
  var
    T: TToken;
    Slot: LongInt;
    Found: TSymbol;
  begin
    Op.Kind := aoNone;
    Op.Reg := 0;
    Op.Bits := 0;
    Op.Value := 0;
    Op.Negative := False;
    Op.Routine := -1;
    Op.Index := -1;
    Op.Scale := 1;
    Op.Disp := 0;
    T := LexerNext(Lex);
    { п÷я─п╣я└я√п╨я│ я─п╬пЇп╪я√я─я┐: qword ptr, dword ptr, word ptr, byte ptr. }
    while (T.Kind in [tkByte, tkWord, tkLongWord, tkQWord]) or
          Mnemonic(T, 'dword') or Mnemonic(T, 'ptr') do
    begin
      if T.Kind = tkByte then Op.Bits := 8
      else if T.Kind = tkWord then Op.Bits := 16
      else if (T.Kind = tkLongWord) or Mnemonic(T, 'dword') then Op.Bits := 32
      else if T.Kind = tkQWord then Op.Bits := 64;
      T := LexerNext(Lex);
    end;
    if T.Kind = tkMinus then
    begin
      T := LexerNext(Lex);
      if T.Kind <> tkInteger then
        Fail(ceUnsupported, Node)
      else
      begin
        Op.Kind := aoImmediate;
        Op.Negative := True;
        Op.Value := QWord(-Int64(T.NumberValue));
      end;
    end
    else if T.Kind = tkLBracket then
      ReadMemory(Op)
    else if T.Kind = tkInteger then
    begin
      Op.Kind := aoImmediate;
      Op.Value := T.NumberValue;
    end
    else if T.Kind = tkIdentifier then
    begin
      if AsmRegister(TokOffset(T), T.Length, Op.Reg, Op.Bits) then
        Op.Kind := aoRegister
      else
      begin
        { п≈п╪я√пҐпҐп╟: п╩п╬п╨п╟п╩я▄пҐп╟ я┤п╦ пЁп╩п╬п╠п╟п╩я▄пҐп╟, я├я√п╩п╬пЁп╬ я─п╬пЇп╪я√я─я┐ я─п╣пЁя√я│я┌я─п╟. }
        Slot := FindLocal(TokOffset(T), T.Length);
        if Slot >= 0 then
          Found := Locals[Slot]
        else
        begin
          Slot := FindGlobal(TokOffset(T), T.Length);
          if Slot >= 0 then
            Found := Globals[Slot];
        end;
        if (Slot >= 0) and Found.IsConst then
        begin
          { п п╬пҐя│я┌п╟пҐя┌п╟ п╡ п╬п©п╣я─п╟пҐпЄя√ asm: FPC я│я┌п╟п╡п╦я┌я▄ я≈я≈ пЇпҐп╟я┤п╣пҐпҐя▐
            п╠п╣пЇп©п╬я│п╣я─п╣пЄпҐя▄п╬, пҐп╟п©я─. `mov eax, Magic`. п═п╟пҐя√я┬п╣ я┌п╟п╨п╣ я√п╪'я▐
            п╡я√пЄп╨п╦пЄп╟п╩п╬я│я▐ я▐п╨ ceUnknownName - я│п╟п╪п╣ пҐп╟ я├я▄п╬п╪я┐ п©п╟пЄп╟п╡
            kernel/src/wsm.vmmouse.pas (Magic = LongWord($564D5868)).
            п≈пҐп╟я┤п╣пҐпҐя▐ п╡пІп╣ пЇпЁп╬я─пҐя┐я┌п╣ п╡ ConstExpr, п╬п╠я┤п╦я│п╩я▌п╡п╟я┌п╦ пҐя√я┤п╬пЁп╬. }
          Op.Kind := aoImmediate;
          Op.Value := QWord(Found.ConstExpr.Value);
          if Found.TypeId <> ttNone then
            Op.Bits := TypeBits(Found.TypeId)
          else
            Op.Bits := 32;
        end
        else if (Slot < 0) or (Found.TypeId = ttNone) or
                (Found.Place = plReference) then
          Fail(ceUnknownName, Node)
        else
        begin
          Op.Kind := aoVariable;
          Op.Symbol := Found;
          Op.Bits := TypeBits(Found.TypeId);
        end;
      end;
    end
    else
      Fail(ceUnsupported, Node);
  end;

  procedure ReadComma;
  var
    T: TToken;
  begin
    T := LexerNext(Lex);
    if T.Kind <> tkComma then
      Fail(ceUnsupported, Node);
  end;

  function IsProtected(const Op: TAsmOperand): Boolean;
  begin
    IsProtected := (Op.Reg = 15) or (not NoFrame and ((Op.Reg = 4) or
      (Op.Reg = 5)));
  end;

  procedure Memory(const Op: TAsmOperand; Reg: LongInt; Load: Boolean);
  var
    BaseReg: LongInt;
    Wide: Boolean;
    Bits: LongInt;
  begin
    Bits := Op.Bits;
    if Op.Symbol.Place = plGlobal then
      BaseReg := 15
    else
      BaseReg := 5;
    if Bits = 16 then
      Emit($66);
    Wide := Bits = 64;
    AsmRex(Wide, Reg, BaseReg, AsmNeedsRex(Bits, Reg));
    if Bits = 8 then
    begin
      if Load then Emit($8A) else Emit($88);
    end
    else
    begin
      if Load then Emit($8B) else Emit($89);
    end;
    Emit($80 or ((Reg and 7) shl 3) or (BaseReg and 7));
    EmitNumber(LongWord(Op.Symbol.Displacement), 4);
  end;

  function IsMemory(const Op: TAsmOperand): Boolean;
  begin
    IsMemory := (Op.Kind = aoMemReg) or (Op.Kind = aoMemVar);
  end;

  { п▒п╟пЇп╟, я√пҐпЄп╣п╨я│ я√ п©п╬п╡пҐп╦п╧ пЇя│я┐п╡ п╬п©п╣я─п╟пҐпЄп╟-п©п╟п╪'я▐я┌я√. п≈п╪я√пҐпҐя√ - я┤п╣я─п╣пЇ r15 я┤п╦ rbp. }
  procedure MemParts(const M: TAsmOperand; out BaseReg, IndexReg: LongInt;
    out Displacement: Int64);
  begin
    IndexReg := M.Index;
    if M.Kind = aoMemVar then
    begin
      if M.Symbol.Place = plGlobal then BaseReg := 15 else BaseReg := 5;
      Displacement := Int64(M.Symbol.Displacement) + M.Disp;
    end
    else
    begin
      BaseReg := M.Reg;
      Displacement := M.Disp;
    end;
  end;

  { [66] REX пЄп╩я▐ п╬п©п╣я─п╟пҐпЄп╟-п©п╟п╪'я▐я┌я√; RegField - я─п╣пЁя√я│я┌я─ я┐ п©п╬п╩я√ reg (п╟п╠п╬ я├п╦я└я─п╟ пЁя─я┐п©п╦). }
  procedure MemPrefix(Bits, RegField: LongInt; const M: TAsmOperand;
    ForceRex: Boolean);
  var
    BaseReg, IndexReg: LongInt;
    Displacement: Int64;
    Value: Byte;
  begin
    MemParts(M, BaseReg, IndexReg, Displacement);
    if Bits = 16 then
      Emit($66);
    Value := $40 or ((RegField shr 3) and 1) shl 2;
    if Bits = 64 then
      Value := Value or 8;
    if (IndexReg >= 8) then
      Value := Value or 2;
    if BaseReg >= 8 then
      Value := Value or 1;
    if (Value <> $40) or ForceRex then
      Emit(Value);
  end;

  { ModRM, SIB я√ пЇя│я┐п╡. rbp/r13 п╠п╣пЇ пЇя│я┐п╡я┐ п©п╬я┌я─п╣п╠я┐я▌я┌я▄ disp8; rsp/r12 - SIB. }
  procedure MemModRm(RegField: LongInt; const M: TAsmOperand);
  var
    BaseReg, IndexReg, ModBits, ScaleBits: LongInt;
    Displacement: Int64;
    Wide: Boolean;
  begin
    MemParts(M, BaseReg, IndexReg, Displacement);
    Wide := M.Kind = aoMemVar;
    if Wide then
      ModBits := $80
    else if (Displacement = 0) and ((BaseReg and 7) <> 5) then
      ModBits := $00
    else if (Displacement >= -128) and (Displacement <= 127) then
      ModBits := $40
    else
      ModBits := $80;
    if (IndexReg >= 0) or ((BaseReg and 7) = 4) then
    begin
      Emit(ModBits or ((RegField and 7) shl 3) or 4);
      case M.Scale of
        2: ScaleBits := 1;
        4: ScaleBits := 2;
        8: ScaleBits := 3;
      else
        ScaleBits := 0;
      end;
      if IndexReg < 0 then
        IndexReg := 4;
      Emit((ScaleBits shl 6) or ((IndexReg and 7) shl 3) or (BaseReg and 7));
    end
    else
      Emit(ModBits or ((RegField and 7) shl 3) or (BaseReg and 7));
    if ModBits = $40 then
      Emit(Byte(Displacement))
    else if ModBits = $80 then
      EmitNumber(QWord(Displacement), 4);
  end;

  { п═п╬пЇя─я▐пЄпҐя√я│я┌я▄ п╬п©п╣я─п╟я├я√я≈ пЇ п©п╟п╪'я▐я┌я┌я▌: пЇ я─п╣пЁя√я│я┌я─п╟, п╟п╠п╬ пЇ п©я─п╣я└я√п╨я│п╟ `qword ptr`. }
  function MemoryBits(const M, Other: TAsmOperand): LongInt;
  begin
    if Other.Kind = aoRegister then
      MemoryBits := Other.Bits
    else
      MemoryBits := M.Bits;
  end;

  procedure ImmediateRange(const B: TAsmOperand; Bits: LongInt);
  begin
    if ((not B.Negative) and (((Bits = 8) and (B.Value > $FF)) or
        ((Bits = 16) and (B.Value > $FFFF)) or
        ((Bits = 32) and (B.Value > $FFFFFFFF)) or
        ((Bits = 64) and (B.Value > $7FFFFFFF)))) or
       (B.Negative and (Int64(B.Value) < -2147483648)) then
      Fail(ceNumberRange, Node);
  end;

  { mov пЇ п©п╟п╪'я▐я┌я┌я▌: reg<-mem (8A/8B), mem<-reg (88/89), mem<-я┤п╦я│п╩п╬ (C6/C7 /0). }
  procedure DoMoveMemory;
  var
    Bits: LongInt;
  begin
    if (A.Kind = aoRegister) and IsMemory(B) then
    begin
      Bits := A.Bits;
      if ((B.Bits <> 0) and (B.Bits <> Bits)) or IsProtected(A) then
      begin
        Fail(ceTypeMismatch, Node);
        Exit;
      end;
      MemPrefix(Bits, A.Reg, B, AsmNeedsRex(Bits, A.Reg));
      if Bits = 8 then Emit($8A) else Emit($8B);
      MemModRm(A.Reg, B);
    end
    else if IsMemory(A) and (B.Kind = aoRegister) then
    begin
      Bits := B.Bits;
      if (A.Bits <> 0) and (A.Bits <> Bits) then
      begin
        Fail(ceTypeMismatch, Node);
        Exit;
      end;
      MemPrefix(Bits, B.Reg, A, AsmNeedsRex(Bits, B.Reg));
      if Bits = 8 then Emit($88) else Emit($89);
      MemModRm(B.Reg, A);
    end
    else if IsMemory(A) and (B.Kind = aoImmediate) and (A.Bits <> 0) then
    begin
      Bits := A.Bits;
      ImmediateRange(B, Bits);
      if Failure <> ceNone then
        Exit;
      MemPrefix(Bits, 0, A, False);
      if Bits = 8 then Emit($C6) else Emit($C7);
      MemModRm(0, A);
      if Bits = 64 then EmitNumber(B.Value, 4) else EmitNumber(B.Value, Bits div 8);
    end
    else
      Fail(ceUnsupported, Node);
  end;

  { add/or/and/sub/xor/cmp пЇ п©п╟п╪'я▐я┌я┌я▌. }
  procedure DoAluMemory(Digit, Base: Byte);
  var
    Bits: LongInt;
    V: Int64;
  begin
    if (A.Kind = aoRegister) and IsMemory(B) then
    begin
      Bits := A.Bits;
      if ((B.Bits <> 0) and (B.Bits <> Bits)) or (IsProtected(A) and (Digit <> 7)) then
      begin
        Fail(ceTypeMismatch, Node);
        Exit;
      end;
      MemPrefix(Bits, A.Reg, B, AsmNeedsRex(Bits, A.Reg));
      if Bits = 8 then Emit(Base + 2) else Emit(Base + 3);
      MemModRm(A.Reg, B);
    end
    else if IsMemory(A) and (B.Kind = aoRegister) then
    begin
      Bits := B.Bits;
      if (A.Bits <> 0) and (A.Bits <> Bits) then
      begin
        Fail(ceTypeMismatch, Node);
        Exit;
      end;
      MemPrefix(Bits, B.Reg, A, AsmNeedsRex(Bits, B.Reg));
      if Bits = 8 then Emit(Base) else Emit(Base + 1);
      MemModRm(B.Reg, A);
    end
    else if IsMemory(A) and (B.Kind = aoImmediate) and (A.Bits <> 0) then
    begin
      Bits := A.Bits;
      ImmediateRange(B, Bits);
      if Failure <> ceNone then
        Exit;
      V := Int64(B.Value);
      MemPrefix(Bits, Digit, A, False);
      if Bits = 8 then
      begin
        Emit($80);
        MemModRm(Digit, A);
        Emit(Byte(V));
      end
      else if (V >= -128) and (V <= 127) then
      begin
        Emit($83);
        MemModRm(Digit, A);
        Emit(Byte(V));
      end
      else
      begin
        Emit($81);
        MemModRm(Digit, A);
        if Bits = 16 then EmitNumber(QWord(V), 2) else EmitNumber(QWord(V), 4);
      end;
    end
    else
      Fail(ceUnsupported, Node);
  end;

  { add/or/and/sub/xor/cmp: reg, reg п╬пЄпҐп╬пЁп╬ я─п╬пЇп╪я√я─я┐ п╟п╠п╬ reg, я┤п╦я│п╩п╬.
    Digit - п©п╬п╩п╣ /r пЁя─я┐п©п╦ 80/81/83, Base - п╨п╬пЄ я└п╬я─п╪п╦ "r/m, r" пЄп╩я▐ 8 п╠я√я┌. }
  procedure DoAlu(Digit, Base: Byte);
  var
    Bits: LongInt;
    V: Int64;
  begin
    ReadOperand(A);
    ReadComma;
    ReadOperand(B);
    if Failure <> ceNone then
      Exit;
    if IsMemory(A) or IsMemory(B) then
    begin
      DoAluMemory(Digit, Base);
      Exit;
    end;
    if (A.Kind <> aoRegister) or ((B.Kind <> aoRegister) and
       (B.Kind <> aoImmediate)) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    Bits := A.Bits;
    if IsProtected(A) and (Digit <> 7) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    if B.Kind = aoRegister then
    begin
      if B.Bits <> Bits then
      begin
        Fail(ceTypeMismatch, Node);
        Exit;
      end;
      if Bits = 16 then
        Emit($66);
      AsmRex(Bits = 64, B.Reg, A.Reg,
        AsmNeedsRex(Bits, A.Reg) or AsmNeedsRex(Bits, B.Reg));
      if Bits = 8 then Emit(Base) else Emit(Base + 1);
      Emit($C0 or ((B.Reg and 7) shl 3) or (A.Reg and 7));
      Exit;
    end;
    V := Int64(B.Value);
    if ((not B.Negative) and (((Bits = 8) and (B.Value > $FF)) or
        ((Bits = 16) and (B.Value > $FFFF)) or
        ((Bits = 32) and (B.Value > $FFFFFFFF)) or
        ((Bits = 64) and (B.Value > $7FFFFFFF)))) or
       (B.Negative and (V < -2147483648)) then
    begin
      Fail(ceNumberRange, Node);
      Exit;
    end;
    if Bits = 16 then
      Emit($66);
    AsmRex(Bits = 64, 0, A.Reg, AsmNeedsRex(Bits, A.Reg));
    if Bits = 8 then
    begin
      Emit($80);
      Emit($C0 or (Digit shl 3) or (A.Reg and 7));
      Emit(Byte(V));
    end
    else if (V >= -128) and (V <= 127) then
    begin
      Emit($83);
      Emit($C0 or (Digit shl 3) or (A.Reg and 7));
      Emit(Byte(V));
    end
    else
    begin
      Emit($81);
      Emit($C0 or (Digit shl 3) or (A.Reg and 7));
      if Bits = 16 then EmitNumber(QWord(V), 2) else EmitNumber(QWord(V), 4);
    end;
  end;

  { test reg, reg. }
  procedure DoTest;
  begin
    ReadOperand(A);
    ReadComma;
    ReadOperand(B);
    if Failure <> ceNone then
      Exit;
    if (A.Kind <> aoRegister) or (B.Kind <> aoRegister) or (A.Bits <> B.Bits) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    if A.Bits = 16 then
      Emit($66);
    AsmRex(A.Bits = 64, B.Reg, A.Reg,
      AsmNeedsRex(A.Bits, A.Reg) or AsmNeedsRex(A.Bits, B.Reg));
    if A.Bits = 8 then Emit($84) else Emit($85);
    Emit($C0 or ((B.Reg and 7) shl 3) or (A.Reg and 7));
  end;

  { inc/dec/not/neg reg: FE/FF (/0 /1), F6/F7 (/2 /3). }
  procedure DoUnary(Short, Long, Digit: Byte);
  begin
    ReadOperand(A);
    if Failure <> ceNone then
      Exit;
    if IsMemory(A) and (A.Bits <> 0) then
    begin
      MemPrefix(A.Bits, Digit, A, False);
      if A.Bits = 8 then Emit(Short) else Emit(Long);
      MemModRm(Digit, A);
      Exit;
    end;
    if (A.Kind <> aoRegister) or IsProtected(A) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    if A.Bits = 16 then
      Emit($66);
    AsmRex(A.Bits = 64, 0, A.Reg, AsmNeedsRex(A.Bits, A.Reg));
    if A.Bits = 8 then Emit(Short) else Emit(Long);
    Emit($C0 or (Digit shl 3) or (A.Reg and 7));
  end;

  { push/pop r64. }
  procedure DoStack(IsPush: Boolean);
  begin
    ReadOperand(A);
    if Failure <> ceNone then
      Exit;
    if (A.Kind <> aoRegister) or (A.Bits <> 64) or IsProtected(A) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    if A.Reg >= 8 then
      Emit($41);
    if IsPush then Emit($50 + (A.Reg and 7)) else Emit($58 + (A.Reg and 7));
  end;

  { пёп╪п╬п╡пҐп╦п╧ п©п╣я─п╣я┘я√пЄ пҐп╟ @п╪я√я┌п╨я┐ (rel32); п╪я√я┌п╨п╟ п╪п╬пІп╣ п╠я┐я┌п╦ п╧ пЄп╟п╩я√ п╡ я┌п╣п╨я│я┌я√. }
  procedure DoJcc(Condition: Byte);
  begin
    Tok := LexerNext(Lex);
    Next := LexerNext(Lex);
    if (Tok.Kind <> tkAt) or (Next.Kind <> tkIdentifier) or
       (FixCount >= MaxAsmFixups) then
      Fail(ceUnsupported, Node)
    else
    begin
      Emit2($0F, Condition);
      FixLabel[FixCount] := TokOffset(Next) * 256 + Next.Length;
      FixPosition[FixCount] := Size;
      Inc(FixCount);
      EmitNumber(0, 4);
    end;
  end;

  { movzx reg, reg8|reg16 (пҐп╟ 16/32/64 п╠я√я┌). }
  procedure DoMovzx;
  begin
    ReadOperand(A);
    ReadComma;
    ReadOperand(B);
    if Failure <> ceNone then
      Exit;
    if (A.Kind = aoRegister) and IsMemory(B) and (B.Bits in [8, 16]) and
       (A.Bits > B.Bits) and not IsProtected(A) then
    begin
      MemPrefix(A.Bits, A.Reg, B, False);
      Emit($0F);
      if B.Bits = 8 then Emit($B6) else Emit($B7);
      MemModRm(A.Reg, B);
      Exit;
    end;
    if (A.Kind <> aoRegister) or (B.Kind <> aoRegister) or (A.Bits <= B.Bits) or
       not (B.Bits in [8, 16]) or IsProtected(A) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    if A.Bits = 16 then
      Emit($66);
    AsmRex(A.Bits = 64, A.Reg, B.Reg, AsmNeedsRex(B.Bits, B.Reg));
    Emit($0F);
    if B.Bits = 8 then Emit($B6) else Emit($B7);
    Emit($C0 or ((A.Reg and 7) shl 3) or (B.Reg and 7));
  end;

  { п░пЄя─п╣я│п╟ пЇп╪я√пҐпҐп╬я≈ я┤п╦ п©я√пЄп©я─п╬пЁя─п╟п╪п╦ п╡ rax-п©п╬пЄя√п╠пҐп╦п╧ я─п╣пЁя√я│я┌я─: lea reg64, [..]. }
  procedure DoLea;
  begin
    ReadOperand(A);
    ReadComma;
    ReadOperand(B);
    if Failure <> ceNone then
      Exit;
    if (A.Kind <> aoRegister) or (A.Bits <> 64) or IsProtected(A) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    if IsMemory(B) then
    begin
      MemPrefix(64, A.Reg, B, False);
      Emit($8D);
      MemModRm(A.Reg, B);
    end
    else if B.Kind = aoMemRoutine then
    begin
      AsmRex(True, A.Reg, 0, False);
      Emit($8D);
      Emit(((A.Reg and 7) shl 3) or 5);          { mod 00, rm 101: rip + disp32 }
      EmitCallTarget(B.Routine);
    end
    else
      Fail(ceUnsupported, Node);
  end;

  { lidt/lgdt [reg] п╟п╠п╬ [пЇп╪я√пҐпҐп╟]. }
  procedure DoDescriptorTable(Digit: Byte);
  begin
    ReadOperand(A);
    if Failure <> ceNone then
      Exit;
    if IsMemory(A) then
    begin
      MemPrefix(32, Digit, A, False);
      Emit2($0F, $01);
      MemModRm(Digit, A);
    end
    else
      Fail(ceUnsupported, Node);
  end;

  { call/jmp пҐп╟ я─п╟пҐя√я┬п╣ п╬пЁп╬п╩п╬я┬п╣пҐя┐ п©я√пЄп©я─п╬пЁя─п╟п╪я┐. }
  procedure DoRoutineTransfer(Opcode: Byte);
  var
    Routine: LongInt;
  begin
    Routine := FindRoutine(TokOffset(Tok), Tok.Length);
    if Routine < 0 then
      Fail(ceUnknownName, Node)
    else
    begin
      Emit(Opcode);
      EmitCallTarget(Routine);
    end;
  end;

  procedure DoMove;
  var
    Bits: LongInt;
  begin
    ReadOperand(A);
    ReadComma;
    ReadOperand(B);
    if Failure <> ceNone then
      Exit;
    if IsMemory(A) or IsMemory(B) then
    begin
      DoMoveMemory;
      Exit;
    end;
    if A.Kind = aoRegister then
    begin
      Bits := A.Bits;
      if IsProtected(A) then
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
      case B.Kind of
        aoImmediate:
          begin
            if ((Bits = 8) and (B.Value > $FF)) or
               ((Bits = 16) and (B.Value > $FFFF)) or
               ((Bits = 32) and (B.Value > $FFFFFFFF)) then
            begin
              Fail(ceNumberRange, Node);
              Exit;
            end;
            if Bits = 16 then
              Emit($66);
            AsmRex(Bits = 64, 0, A.Reg, AsmNeedsRex(Bits, A.Reg));
            if Bits = 8 then
              Emit($B0 + (A.Reg and 7))
            else
              Emit($B8 + (A.Reg and 7));
            EmitNumber(B.Value, Bits div 8);
          end;
        aoRegister:
          begin
            if B.Bits <> Bits then
            begin
              Fail(ceTypeMismatch, Node);
              Exit;
            end;
            if Bits = 16 then
              Emit($66);
            AsmRex(Bits = 64, B.Reg, A.Reg,
              AsmNeedsRex(Bits, A.Reg) or AsmNeedsRex(Bits, B.Reg));
            if Bits = 8 then Emit($88) else Emit($89);
            Emit($C0 or ((B.Reg and 7) shl 3) or (A.Reg and 7));
          end;
        aoVariable:
          begin
            if B.Bits <> Bits then
              Fail(ceTypeMismatch, Node)
            else
              Memory(B, A.Reg, True);
          end;
      else
        Fail(ceUnsupported, Node);
      end;
    end
    else if (A.Kind = aoVariable) and (B.Kind = aoRegister) then
    begin
      if A.Bits <> B.Bits then
        Fail(ceTypeMismatch, Node)
      else
        Memory(A, B.Reg, False);
    end
    else
      Fail(ceUnsupported, Node);
  end;

  { out п©п╬я─я┌, al|ax|eax; in al|ax|eax, п©п╬я─я┌. п÷п╬я─я┌ - dx п╟п╠п╬ п╠п╟п╧я┌п╬п╡п╟ я│я┌п╟п╩п╟. }
  procedure DoPort(IsOut: Boolean);
  var
    Port, Data: TAsmOperand;
    Op: Byte;
  begin
    if IsOut then
    begin
      ReadOperand(Port);
      ReadComma;
      ReadOperand(Data);
    end
    else
    begin
      ReadOperand(Data);
      ReadComma;
      ReadOperand(Port);
    end;
    if Failure <> ceNone then
      Exit;
    if (Data.Kind <> aoRegister) or (Data.Reg <> 0) or (Data.Bits = 64) or
       not (((Port.Kind = aoRegister) and (Port.Reg = 2) and
             (Port.Bits = 16)) or
            ((Port.Kind = aoImmediate) and (Port.Value <= $FF))) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    if Data.Bits = 16 then
      Emit($66);
    if Port.Kind = aoRegister then
    begin
      if IsOut then Op := $EE else Op := $EC;
      if Data.Bits <> 8 then
        Inc(Op);
      Emit(Op);
    end
    else
    begin
      if IsOut then Op := $E6 else Op := $E4;
      if Data.Bits <> 8 then
        Inc(Op);
      Emit(Op);
      Emit(Byte(Port.Value));
    end;
  end;

begin
  Base := Tree^.Nodes[Node].StartOffset;
  LexerInit(Lex, Text + Base, TextLength - Base);
  LabelCount := 0;
  FixCount := 0;
  Tok := LexerNext(Lex);                 { asm }
  Done := False;
  while (not Done) and (Failure = ceNone) do
  begin
    Tok := LexerNext(Lex);
    if Tok.Kind = tkEnd then
      Done := True
    else if (Tok.Kind = tkEof) or (Tok.Kind = tkInvalid) then
      Fail(ceUnsupported, Node)
    else if Tok.Kind = tkAt then
    begin
      Tok := LexerNext(Lex);
      Next := LexerNext(Lex);
      if (Tok.Kind <> tkIdentifier) or (Next.Kind <> tkColon) or
         (LabelCount >= MaxAsmLabels) or
         (FindLabel(TokOffset(Tok), Tok.Length) >= 0) then
        Fail(ceDuplicateName, Node)
      else
      begin
        LabelOffset[LabelCount] := TokOffset(Tok);
        LabelLength[LabelCount] := Tok.Length;
        LabelPosition[LabelCount] := Size;
        Inc(LabelCount);
      end;
    end
    else if Mnemonic(Tok, 'jmp') then
    begin
      Tok := LexerNext(Lex);
      if Tok.Kind <> tkIdentifier then
        Next := LexerNext(Lex);
      if Tok.Kind = tkIdentifier then
        DoRoutineTransfer($E9)
      else if (Tok.Kind <> tkAt) or (Next.Kind <> tkIdentifier) or
         (FixCount >= MaxAsmFixups) then
        Fail(ceUnsupported, Node)
      else
      begin
        Emit($E9);
        { п°я√я┌п╨п╦ я┴п╣ пҐп╣ п╡я│я√ п╡я√пЄп╬п╪я√: пЇп╟п©п╟п╪'я▐я┌п╬п╡я┐я■п╪п╬ я√п╪'я▐ пЇп╟ пЇя│я┐п╡п╬п╪. }
        FixLabel[FixCount] := TokOffset(Next) * 256 + Next.Length;
        FixPosition[FixCount] := Size;
        Inc(FixCount);
        EmitNumber(0, 4);
      end;
    end
    else if Mnemonic(Tok, 'mov') then
      DoMove
    else if Mnemonic(Tok, 'xor') then DoAlu(6, $30)
    else if Mnemonic(Tok, 'add') then DoAlu(0, $00)
    else if Mnemonic(Tok, 'or') then DoAlu(1, $08)
    else if Mnemonic(Tok, 'and') then DoAlu(4, $20)
    else if Mnemonic(Tok, 'sub') then DoAlu(5, $28)
    else if Mnemonic(Tok, 'cmp') then DoAlu(7, $38)
    else if Mnemonic(Tok, 'test') then DoTest
    else if Mnemonic(Tok, 'inc') then DoUnary($FE, $FF, 0)
    else if Mnemonic(Tok, 'dec') then DoUnary($FE, $FF, 1)
    else if Mnemonic(Tok, 'not') then DoUnary($F6, $F7, 2)
    else if Mnemonic(Tok, 'neg') then DoUnary($F6, $F7, 3)
    else if Mnemonic(Tok, 'push') then DoStack(True)
    else if Mnemonic(Tok, 'pop') then DoStack(False)
    else if Mnemonic(Tok, 'pushfq') then Emit($9C)
    else if Mnemonic(Tok, 'popfq') then Emit($9D)
    else if Mnemonic(Tok, 'movzx') then DoMovzx
    else if Mnemonic(Tok, 'lea') then DoLea
    else if Mnemonic(Tok, 'lidt') then DoDescriptorTable(3)
    else if Mnemonic(Tok, 'lgdt') then DoDescriptorTable(2)
    else if Mnemonic(Tok, 'je') or Mnemonic(Tok, 'jz') then DoJcc($84)
    else if Mnemonic(Tok, 'jne') or Mnemonic(Tok, 'jnz') then DoJcc($85)
    else if Mnemonic(Tok, 'jb') or Mnemonic(Tok, 'jc') then DoJcc($82)
    else if Mnemonic(Tok, 'jae') or Mnemonic(Tok, 'jnc') then DoJcc($83)
    else if Mnemonic(Tok, 'jbe') then DoJcc($86)
    else if Mnemonic(Tok, 'ja') then DoJcc($87)
    else if Mnemonic(Tok, 'jl') then DoJcc($8C)
    else if Mnemonic(Tok, 'jge') then DoJcc($8D)
    else if Mnemonic(Tok, 'jle') then DoJcc($8E)
    else if Mnemonic(Tok, 'jg') then DoJcc($8F)
    else if Mnemonic(Tok, 'js') then DoJcc($88)
    else if Mnemonic(Tok, 'jns') then DoJcc($89)
    else if Mnemonic(Tok, 'call') then
    begin
      Tok := LexerNext(Lex);
      DoRoutineTransfer($E8);
    end
    else if Mnemonic(Tok, 'out') then
      DoPort(True)
    else if Mnemonic(Tok, 'in') then
      DoPort(False)
    else if Mnemonic(Tok, 'cli') then Emit($FA)
    else if Mnemonic(Tok, 'sti') then Emit($FB)
    else if Mnemonic(Tok, 'hlt') then Emit($F4)
    else if Mnemonic(Tok, 'pause') then Emit2($F3, $90)
    else if Mnemonic(Tok, 'cld') then Emit($FC)
    else if Mnemonic(Tok, 'cpuid') then Emit2($0F, $A2)
    else if Mnemonic(Tok, 'xgetbv') then Emit3($0F, $01, $D0)
    else if Mnemonic(Tok, 'rdtsc') then Emit2($0F, $31)
    else if Mnemonic(Tok, 'rdtscp') then Emit3($0F, $01, $F9)
    else if Mnemonic(Tok, 'syscall') then Emit2($0F, $05)
    else if Mnemonic(Tok, 'ret') and NoFrame then Emit($C3)
    else if Mnemonic(Tok, 'iretq') and NoFrame then Emit2($48, $CF)
    else
      Fail(ceUnsupported, Node);
  end;
  if Failure <> ceNone then
    Exit;
  for I := 0 to FixCount - 1 do
  begin
    Index := FindLabel(FixLabel[I] div 256, FixLabel[I] mod 256);
    if Index < 0 then
    begin
      Fail(ceUnknownName, Node);
      Exit;
    end;
    Patch(FixPosition[I], LabelPosition[Index] - (FixPosition[I] + 4));
  end;
end;

procedure Statement(Node: TAstNodeId);
var
  First, Second, Third, Child: TAstNodeId;
  SkipThen, SkipElse, Start: LongInt;
begin
  if (Failure <> ceNone) or (Node < 0) then
    Exit;
  First := Tree^.Nodes[Node].FirstChild;

  case Tree^.Nodes[Node].Kind of
    akCompoundStatement:
      begin
        Child := First;
        while Child >= 0 do
        begin
          Statement(Child);
          Child := Tree^.Nodes[Child].NextSibling;
        end;
      end;

    akEmptyStatement: ;

    akAssignment:
      Assignment(Node);

    akCallExpression:
      Call(Node);

    akIfStatement:
      begin
        Second := Tree^.Nodes[First].NextSibling;
        if Second < 0 then
        begin
          Fail(ceUnsupported, Node);
          Exit;
        end;
        Third := Tree^.Nodes[Second].NextSibling;
        Condition(First);
        SkipThen := JumpIfFalse;
        Statement(Second);
        if Third < 0 then
          Land(SkipThen)
        else
        begin
          SkipElse := Jump($E9, 0);
          Land(SkipThen);
          Statement(Third);
          Land(SkipElse);
        end;
      end;

    akWhileStatement:
      begin
        Second := Tree^.Nodes[First].NextSibling;
        Start := Size;
        EnterLoop(Start);
        { п║я▌пЄп╦ п©п╬п╡п╣я─я┌п╟я■ п©п╣я─п╣я┘я√пЄ пҐп╟пЇп╟пЄ, я┌п╬пІ п©п╣я─я┬п╟ я√пҐя│я┌я─я┐п╨я├я√я▐ я┐п╪п╬п╡п╦ пҐп╣ п╪п╬пІп╣
          я│п©п╦я─п╟я┌п╦я│я▐ пҐп╟ я┌п╣, я┴п╬ п╩п╦я┬п╦п╩п╬я│я▄ я┐ rax п╡я√пЄ п©п╬п©п╣я─п╣пЄпҐя▄п╬пЁп╬ пЇп╟п©п╦я│я┐:
          п©я─п╦ пЄя─я┐пЁя√п╧ я√я┌п╣я─п╟я├я√я≈ rax я┐пІп╣ я√пҐя┬п╦п╧. }
        LastStoreEnd := -1;
        Condition(First);
        SkipThen := JumpIfFalse;
        Statement(Second);
        JumpBack($E9, 0, Start);
        Land(SkipThen);
        LeaveLoop;
      end;

    akRepeatStatement:
      begin
        { п·п©п╣я─п╟я┌п╬я─п╦ я┌я√п╩п╟, п╟ п╬я│я┌п╟пҐпҐя√п╧ пҐп╟я┴п╟пЄп╬п╨ - я┐п╪п╬п╡п╟ п╡п╦я┘п╬пЄя┐. }
        Start := Size;
        { п²п╟я│я┌я┐п©пҐп╟ я√я┌п╣я─п╟я├я√я▐ repeat п©п╬я┤п╦пҐп╟я■я┌я▄я│я▐ пЇ п©п╣я─п╣п╡я√я─п╨п╦ я┐п╪п╬п╡п╦, п╟ пҐп╣ пЇ
          п©п╬я┤п╟я┌п╨я┐ я┌я√п╩п╟, я┌п╬пІ я├я√п╩я▄ continue я│я┌п╟п╡п╦п╪п╬ п╡пІп╣ п©я√я│п╩я▐ я┌я√п╩п╟. }
        EnterLoop(-1);
        { п╒я√п╩п╬ - я├я√п╩я▄ п©п╣я─п╣я┘п╬пЄя┐ пҐп╟пЇп╟пЄ, п╨п╬п╩п╦ я┐п╪п╬п╡п╟ я┘п╦п╠пҐп╟: п©п╣я─я┬п╦п╧ пЇп╟п©п╦я│ я┐ я┌я√п╩я√
          пҐп╣ п╪п╬пІпҐп╟ я│п╨п╩п╣я▌п╡п╟я┌п╦ пЇ я┤п╦я┌п╟пҐпҐя▐п╪, я┴п╬ п╩п╦я┬п╦п╩п╬я│я▄ п╡я√пЄ п╨п╬пЄя┐ пЄп╬ я├п╦п╨п╩я┐. }
        LastStoreEnd := -1;
        Child := First;
        while (Child >= 0) and (Tree^.Nodes[Child].NextSibling >= 0) do
        begin
          Statement(Child);
          Child := Tree^.Nodes[Child].NextSibling;
        end;
        { п╒я√п╩п╬ п╡пІп╣ пЇпЁп╣пҐп╣я─п╬п╡п╟пҐп╣, я┌п╬пІ continue я┐ пҐя▄п╬п╪я┐ я┤п╣п╨п╟я■ пҐп╟ я├я▌ п╟пЄя─п╣я│я┐. }
        LandContinues;
        Condition(Child);
        SkipThen := JumpIfFalse;
        { пёп╪п╬п╡п╟ я┘п╦п╠пҐп╟ - п©п╬п╡п╣я─пҐя┐я┌п╦я│я▐ пҐп╟ п©п╬я┤п╟я┌п╬п╨. }
        Patch(SkipThen, Start - (SkipThen + 4));
        LeaveLoop;
      end;

    akForStatement:
      ForStatement(Node);

    akBreakStatement:
      begin
        if (LoopNest <= 0) or (BreakCount >= MaxBreakJumps) then
        begin
          Fail(ceUnsupported, Node);
          Exit;
        end;
        BreakJumps[BreakCount] := Jump($E9, 0);   { jmp - п╟пЄя─п╣я│п╟ п╡ LeaveLoop }
        Inc(BreakCount);
      end;

    akContinueStatement:
      begin
        if LoopNest <= 0 then
        begin
          Fail(ceUnsupported, Node);
          Exit;
        end;
        if ContinueTarget[LoopNest - 1] >= 0 then
          JumpBack($E9, 0, ContinueTarget[LoopNest - 1])
        else
        begin
          { for: п╨я─п╬п╨ п╩я√я┤п╦п╩я▄пҐп╦п╨п╟ я┴п╣ пҐп╣ пЇпЁп╣пҐп╣я─п╬п╡п╟пҐп╦п╧ - п©п╟я┌я┤п╦п╪п╬ п©я√пЇпҐя√я┬п╣. }
          if ContinueCount >= MaxBreakJumps then
          begin
            Fail(ceUnsupported, Node);
            Exit;
          end;
          ContinueJumps[ContinueCount] := Jump($E9, 0);
          Inc(ContinueCount);
        end;
      end;

    akCaseStatement:
      CaseStatement(Node);

    akAssemblerStatement:
      AsmStatement(Node, AsmRoutine);

    akTryFinallyStatement:
      begin
        { п▓п╦пҐя▐я┌п╨я√п╡ я┐ п©я√пЄп╪пҐп╬пІп╦пҐя√ пҐп╣п╪п╟я■, я┌п╬пІ "пҐп╟я─п╣я┬я┌я√" - я├п╣ пЇп╡п╦я┤п╟п╧пҐп╟
          п©п╬я│п╩я√пЄп╬п╡пҐя√я│я┌я▄ п╬пЄя─п╟пЇя┐ п©я√я│п╩я▐ я┌я√п╩п╟: я√пҐя┬п╬пЁп╬ я┬п╩я▐я┘я┐ п╡п╦п╧я┌п╦ пЇ try пҐп╣п╪п╟я■,
          п╨я─я√п╪ `exit`, я▐п╨п╦п╧ я┌я┐я┌ п╡я√пЄп╪п╬п╡п╩п╣пҐп╬. }
        Second := Tree^.Nodes[First].NextSibling;
        if (First < 0) or (Second < 0) or
           (Tree^.Nodes[Second].NextSibling >= 0) then
        begin
          Fail(ceUnsupported, Node);
          Exit;
        end;
        Inc(TryDepth);
        Statement(First);
        Dec(TryDepth);
        Statement(Second);
      end;
  else
    Fail(ceUnsupported, Node);
  end;
end;

{ ---------- п╬пЁп╬п╩п╬я┬п╣пҐпҐя▐ ---------- }

{ п├п╪п╣пҐп╟, я▐п╨я√ п╡ п©я√пЄп╪пҐп╬пІп╦пҐя√ пҐп╣ п╪п╬пІпҐп╟ п©п╣я─п╣п╡п╦пЇпҐп╟я┤п╟я┌п╦. }
function Reserved(Node: TAstNodeId): Boolean;
var
  Offset, Length: LongInt;
begin
  NameSpan(Node, Offset, Length);
  Reserved := WordIs(Offset, Length, 'halt') or
    WordIs(Offset, Length, 'runerror') or
    WordIs(Offset, Length, 'exit') or WordIs(Offset, Length, 'inc') or
    WordIs(Offset, Length, 'dec') or WordIs(Offset, Length, 'ord') or
    WordIs(Offset, Length, 'chr') or WordIs(Offset, Length, 'sizeof') or
    (TypeByName(Offset, Length) <> ttNone);
end;

function TakenInModule(Node: TAstNodeId): Boolean;
var
  Offset, Length: LongInt;
begin
  NameSpan(Node, Offset, Length);
  TakenInModule := Reserved(Node) or (FindOwnGlobal(Offset, Length) >= 0) or
    (FindOwnUserType(Offset, Length) >= 0) or
    (FindOwnRoutine(Offset, Length) >= 0) or
    ((ProgramName >= 0) and SameName(PtrInt(Text) + Offset, Length,
      Tree^.Nodes[ProgramName].StartOffset, NodeLength(ProgramName)));
end;

procedure AddGlobal(Node: TAstNodeId; const Symbol: TSymbol);
begin
  if TakenInModule(Node) then
    Fail(ceDuplicateName, Node)
  else if GlobalCount >= KISTOCHKA_MAX_VARIABLES then
    Fail(ceTooLarge, Node)
  else
  begin
    Globals[GlobalCount] := Symbol;
    Globals[GlobalCount].Module := CompilingModule;
    NameAddress(Node, Globals[GlobalCount].Offset, Globals[GlobalCount].Length);
    Inc(GlobalCount);
  end;
end;

procedure AddLocal(Node: TAstNodeId; const Symbol: TSymbol);
var
  Offset, Length: LongInt;
begin
  NameSpan(Node, Offset, Length);
  if Reserved(Node) or (FindLocal(Offset, Length) >= 0) or
     SameName(Routines[Current].Offset, Routines[Current].Length,
       Offset, Length) or
     ((not SourceUsesFpcMode) and InFunction and
       WordIs(Offset, Length, 'result')) then
    Fail(ceDuplicateName, Node)
  else if LocalCount >= KISTOCHKA_MAX_LOCALS then
    Fail(ceTooLarge, Node)
  else
  begin
    Locals[LocalCount] := Symbol;
    Locals[LocalCount].Offset := PtrInt(Text) + Offset;
    Locals[LocalCount].Length := Length;
    Inc(LocalCount);
  end;
end;

function BlankSymbol: TSymbol;
begin
  Result.Offset := 0;
  Result.Length := 0;
  Result.Module := 0;
  Result.IsConst := False;
  Result.Place := plGlobal;
  Result.Displacement := 0;
  Result.Level := 0;
  Result.TypeId := ttNone;
  Result.Desc := 0;
  Result.ReadOnly := False;
  Result.ConstExpr := ConstExprOf(ecS, 0);
end;

{ п║п╣п╨я├я√я▐ var: пЁп╩п╬п╠п╟п╩я▄пҐп╟ п╡ п©я─п╬пЁя─п╟п╪я√, п╩п╬п╨п╟п╩я▄пҐп╟ п╡ п©я√пЄп©я─п╬пЁя─п╟п╪я√. }
function IsTypeNodeKind(Kind: TAstNodeKind): Boolean;
begin
  IsTypeNodeKind := (Kind = akNamedType) or (Kind = akPointerType) or
    (Kind = akProceduralType) or (Kind = akArrayType) or
    (Kind = akRecordType) or (Kind = akEnumerationType) or
    (Kind = akSetType);
end;

procedure DeclareEnumValues(TypeNode: TAstNodeId; D: LongInt);
var
  Child: TAstNodeId;
  Symbol: TSymbol;
  Value: LongInt;
begin
  Child := Tree^.Nodes[TypeNode].FirstChild;
  Value := 0;
  while (Child >= 0) and (Failure = ceNone) do
  begin
    Symbol := BlankSymbol;
    Symbol.IsConst := True;
    Symbol.TypeId := ScalarOf(D);
    Symbol.Desc := D;
    Symbol.ReadOnly := True;
    Symbol.ConstExpr := ExprOfDesc(D);
    Symbol.ConstExpr.IsConst := True;
    Symbol.ConstExpr.Value := Value;
    AddGlobal(Child, Symbol);
    Inc(Value);
    Child := Tree^.Nodes[Child].NextSibling;
  end;
end;

procedure DeclareVariables(Section: TAstNodeId; var FrameSlots: LongInt);
var
  Declaration, Child, TypeNode, InitNode: TAstNodeId;
  Symbol: TSymbol;
  D, Slots, Skip, Start: LongInt;
begin
  Declaration := Tree^.Nodes[Section].FirstChild;
  while (Declaration >= 0) and (Failure = ceNone) do
  begin
    { `X: T = пЇпҐп╟я┤п╣пҐпҐя▐`: п╬я│я┌п╟пҐпҐя√п╧ пҐп╟я┴п╟пЄп╬п╨ - п╡п╦я─п╟пЇ, п╟ я┌п╦п© п©п╣я─п╣пЄ пҐп╦п╪. }
    InitNode := -1;
    TypeNode := Tree^.Nodes[Declaration].LastChild;
    if not IsTypeNodeKind(Tree^.Nodes[TypeNode].Kind) then
    begin
      InitNode := TypeNode;
      TypeNode := Tree^.Nodes[Declaration].FirstChild;
      while (TypeNode >= 0) and (Tree^.Nodes[TypeNode].NextSibling <> InitNode) do
        TypeNode := Tree^.Nodes[TypeNode].NextSibling;
      if (TypeNode < 0) or (Current >= 0) then
      begin
        Fail(ceUnsupported, Declaration);
        Exit;
      end;
    end;
    D := ResolveType(TypeNode);
    if D < 0 then
    begin
      Fail(ceUnsupported, Declaration);
      Exit;
    end;
    if (InitNode >= 0) and ((Descs[D].Kind = dkArray) or
       (Descs[D].Kind = dkRecord)) then
    begin
      Fail(ceUnsupported, Declaration);
      Exit;
    end;
    Slots := (Descs[D].Size + 7) div 8;
    Child := Tree^.Nodes[Declaration].FirstChild;
    if (InitNode >= 0) and (Tree^.Nodes[Child].NextSibling <> TypeNode) then
    begin
      Fail(ceUnsupported, Declaration);   { я√пҐя√я├я√п╟п╩я√пЇп╟я┌п╬я─ п╩п╦я┬п╣ пЄп╩я▐ п╬пЄпҐп╬пЁп╬ я√п╪п╣пҐя√ }
      Exit;
    end;
    while (Child >= 0) and (Child <> TypeNode) and (Failure = ceNone) do
    begin
      Symbol := BlankSymbol;
      Symbol.TypeId := ScalarOf(D);
      Symbol.Desc := D;
      if Tree^.Nodes[Child].Kind <> akIdentifier then
        Fail(ceUnsupported, Child)
      else if Current >= 0 then
      begin
        Inc(FrameSlots, Slots);
        if FrameSlots * 8 > MaxFrame then
          Fail(ceTooLarge, Child);
        Symbol.Place := plFrame;
        Symbol.Displacement := -8 * FrameSlots;
        AddLocal(Child, Symbol);
      end
      else
      begin
        Inc(GlobalSlots, Slots);
        if GlobalSlots * 8 > GlobalLimit then
          Fail(ceTooLarge, Child);
        Symbol.Place := plGlobal;
        Symbol.Displacement := -8 * GlobalSlots;
        AddGlobal(Child, Symbol);
        if (InitNode >= 0) and (Failure = ceNone) then
        begin
          if InitCount >= MaxInitThunks then
          begin
            Fail(ceTooLarge, Child);
            Exit;
          end;
          Skip := Jump($E9, 0);
          Start := Size;
          ExpressionForDesc(InitNode, D);
          if Failure = ceNone then
            StoreTo(Symbol);
          Emit($C3);                     { ret }
          Land(Skip);
          InitThunk[InitCount] := Start;
          Inc(InitCount);
        end;
      end;
      Child := Tree^.Nodes[Child].NextSibling;
    end;
    Declaration := Tree^.Nodes[Declaration].NextSibling;
  end;
end;

{ type-я│п╣п╨я├я√я▐: я√п╪п╣пҐп╟ я│п╨п╩п╟пЄп╣пҐп╦я┘ я┌п╦п©я√п╡ (пЇп╟п©п╦я│п╦, п╪п╟я│п╦п╡п╦, п╡п╨п╟пЇя√п╡пҐп╦п╨п╦, п©я│п╣п╡пЄп╬пҐя√п╪п╦). }
procedure DeclareTypes(Section: TAstNodeId);
var
  Declaration, Name, TypeNode: TAstNodeId;
  D, FwdIndex: LongInt;
begin
  if Current >= 0 then
  begin
    Fail(ceUnsupported, Section);
    Exit;
  end;
  Declaration := Tree^.Nodes[Section].FirstChild;
  while (Declaration >= 0) and (Failure = ceNone) do
  begin
    Name := Tree^.Nodes[Declaration].FirstChild;
    TypeNode := Tree^.Nodes[Declaration].LastChild;
    if (Name < 0) or (Name = TypeNode) or
       (Tree^.Nodes[Name].Kind <> akIdentifier) then
    begin
      Fail(ceUnsupported, Declaration);
      Exit;
    end;
    D := ResolveType(TypeNode);
    if D < 0 then
    begin
      Fail(ceUnsupported, Declaration);
      Exit;
    end;
    { п▓п©п╣я─п╣пЄ пҐп╟пЇп╡п╟пҐп╦п╧ я┌п╦п©: пЄп╬п©п╦я│я┐я■п╪п╬ п╡п╪я√я│я┌ я┐ п╡пІп╣ п╡п╦пЄя√п╩п╣пҐп╣ п╪я√я│я├п╣,
      я┴п╬п╠ п╡п╨п╟пЇя√п╡пҐп╦п╨п╦, я│я┌п╡п╬я─п╣пҐя√ я─п╟пҐя√я┬п╣, п©п╬п╠п╟я┤п╦п╩п╦ я│п©я─п╟п╡пІпҐя√п╧ п╬п©п╦я│. }
    FwdIndex := FindOwnUserType(Tree^.Nodes[Name].StartOffset,
      NodeLength(Name));
    if (FwdIndex >= 0) and UserTypes[FwdIndex].IsForward then
    begin
      Descs[UserTypes[FwdIndex].Desc] := Descs[D];
      UserTypes[FwdIndex].IsForward := False;
      Declaration := Tree^.Nodes[Declaration].NextSibling;
      Continue;
    end;
    if TakenInModule(Name) or (UserTypeCount >= MaxUserTypes) then
    begin
      Fail(ceDuplicateName, Name);
      Exit;
    end;
    NameAddress(Name, UserTypes[UserTypeCount].NameOffset,
      UserTypes[UserTypeCount].NameLength);
    UserTypes[UserTypeCount].Module := CompilingModule;
    UserTypes[UserTypeCount].Desc := D;
    Inc(UserTypeCount);
    if Descs[D].Kind = dkEnum then
      DeclareEnumValues(TypeNode, D);
    Declaration := Tree^.Nodes[Declaration].NextSibling;
  end;
end;

{ п║я┌п╟п╩я√я│я┌я▄ п©п╣я─п╣п╡я√я─я▐я■я┌я▄я│я▐ пЄп╬ п╡п╦пЄя√п╩п╣пҐпҐя▐ я│я┘п╬п╡п╦я┴п╟ п╧ пЁп╣пҐп╣я─п╟я├я√я≈ я│я┌п╟я─я┌п╬п╡п╬пЁп╬ п╨п╬пЄя┐.
  PChar-п╩я√я┌п╣я─п╟п╩ - я■пЄп╦пҐп╦п╧ п╡п╦пҐя▐я┌п╬п╨ я√пЇ TryConst: п╡я√пҐ пІп╦п╡п╣ п╡ п©я┐п╩я√ я─я▐пЄп╨я√п╡. }
function IsConstArrayElement(Node: TAstNodeId; ElemDesc: LongInt): Boolean;
var
  E: TExpr;
begin
  Result := TryConst(Node, E);
  if Result then
  begin
    Result := AssignableDesc(ElemDesc, E) or
      (IsPointerDesc(ElemDesc) and
       (Descs[ElemDesc].Target = Ord(ttChar)) and (E.Cls = ecC));
    Exit;
  end;
  while (Node >= 0) and (Tree^.Nodes[Node].Kind = akExpression) do
    Node := Tree^.Nodes[Node].LastChild;
  Result := IsPointerDesc(ElemDesc) and
    (Descs[ElemDesc].Target = Ord(ttChar)) and
    (Node >= 0) and (Tree^.Nodes[Node].Kind = akStringLiteral);
end;

{ Елемент сталої `array[..] of ShortString`: дозволений лише рядковий
  літерал. Розкладку 256 байтів рахує пул (PoolAddShortString), тож перевірка
  тут така сама, як у параметра `const ShortString`. }
function IsShortStringLiteralElement(Node: TAstNodeId): Boolean;
begin
  while (Node >= 0) and (Tree^.Nodes[Node].Kind = akExpression) do
    Node := Tree^.Nodes[Node].LastChild;
  Result := (Node >= 0) and (Tree^.Nodes[Node].Kind = akStringLiteral);
end;

{ Сталий масив `C: array[a..b] of T = (e1, ...)`: статичне сховище в глобальній
  області (тільки для читання), заповнюється стартовим фрагментом. Локальний
  сталий масив теж статичний: значення не змінюються між викликами. }
procedure DeclareConstArray(Name, TypeNode: TAstNodeId; D: LongInt);
var
  Symbol: TSymbol;
  Item: TAstNodeId;
  ElemDesc, Count, I, Skip, Start, Slots, Offset, StrNode: LongInt;
  StoreType: TTypeId;
  StrElements, Ok: Boolean;
begin
  ElemDesc := Descs[D].Elem;
  Count := Descs[D].Hi - Descs[D].Lo + 1;
  StoreType := ScalarOf(ElemDesc);
  if IsPointerDesc(ElemDesc) then
    StoreType := ttInt64;
  { Елемент ShortString: скалярного типу в нього немає, але стала має ту саму
    256-байтову розкладку, що змінна, тож елемент копіюється з пулу цілим
    блоком. }
  StrElements := Descs[ElemDesc].ShortStr;
  if ((StoreType = ttNone) and not StrElements) or (Count < 1) or
     (InitCount >= MaxInitThunks) then
  begin
    Fail(ceUnsupported, Name);
    Exit;
  end;
  { п я√п╩я▄п╨я√я│я┌я▄ п╣п╩п╣п╪п╣пҐя┌я√п╡ п╪п╟я■ пЇп╠я√пЁп╟я┌п╦я│я▐ пЇ пЄп╬п╡пІп╦пҐп╬я▌ п╪п╟я│п╦п╡я┐. }
  Item := Tree^.Nodes[TypeNode].NextSibling;
  I := 0;
  while Item >= 0 do
  begin
    Inc(I);
    if StrElements then
      Ok := IsShortStringLiteralElement(Item)
    else
      Ok := IsConstArrayElement(Item, ElemDesc);
    if not Ok then
    begin
      { п├пҐп╟п╨я┬п╣ п╩п╬п╨п╟п╩я▄пҐп╟ я│я┌п╟п╩п╟ п╪п╬пЁп╩п╟ п╠ я┤п╦я┌п╟я┌п╦ п©п╟я─п╟п╪п╣я┌я─ пЇ пҐп╣я√я│пҐя┐я▌я┤п╬пЁп╬ п╨п╟пЄя─я┐
        п©я√пЄ я┤п╟я│ пЇп╟п©я┐я│п╨я┐ п©я─п╬пЁя─п╟п╪п╦, я┴п╣ пЄп╬ п©п╣я─я┬п╬пЁп╬ п╡п╦п╨п╩п╦п╨я┐ п©я√пЄп©я─п╬пЁя─п╟п╪п╦. }
      Fail(ceTypeMismatch, Item);
      Exit;
    end;
    Item := Tree^.Nodes[Item].NextSibling;
  end;
  if I <> Count then
  begin
    Fail(ceTypeMismatch, Name);
    Exit;
  end;
  if TakenInModule(Name) and (Current < 0) then
  begin
    Fail(ceDuplicateName, Name);
    Exit;
  end;
  Slots := (Descs[D].Size + 7) div 8;
  Inc(GlobalSlots, Slots);
  if GlobalSlots * 8 > GlobalLimit then
  begin
    Fail(ceTooLarge, Name);
    Exit;
  end;
  Symbol := BlankSymbol;
  Symbol.TypeId := ttNone;
  Symbol.Desc := D;
  Symbol.Place := plGlobal;
  Symbol.Displacement := -8 * GlobalSlots;
  Symbol.ReadOnly := True;
  if Current >= 0 then
    AddLocal(Name, Symbol)
  else
    AddGlobal(Name, Symbol);
  Skip := Jump($E9, 0);
  Start := Size;
  Item := Tree^.Nodes[TypeNode].NextSibling;
  I := 0;
  while (Item >= 0) and (Failure = ceNone) do
  begin
    { Попередній прохід уже довів сталість кожного елемента. }
    if StrElements then
    begin
      { Копія цілого 256-байтового блока з пулу: довжина в [0], байти далі,
        решта - нулі. Той самий образ, що дає FPC для сталої-масиву рядків. }
      StrNode := Item;
      while (StrNode >= 0) and (Tree^.Nodes[StrNode].Kind = akExpression) do
        StrNode := Tree^.Nodes[StrNode].LastChild;
      EmitAddress(plGlobal, Symbol.Displacement + I * Descs[ElemDesc].Size, 0);
      Emit3($48, $89, $C7);              { mov rdi, rax: адреса елемента }
      Offset := PoolAddShortString(StrNode);
      if Failure = ceNone then
        LoadPoolAddress(Offset, StrNode);{ rax: блок сталої з пулу }
      Emit3($48, $89, $C6);              { mov rsi, rax }
      Emit($B9);                         { mov ecx, розмір елемента }
      EmitNumber(Descs[ElemDesc].Size, 4);
      Emit2($F3, $A4);                   { rep movsb }
    end
    else
    begin
      ExpressionForDesc(Item, ElemDesc);
      if Failure = ceNone then
        EmitStore(StoreType, plGlobal,
          Symbol.Displacement + I * Descs[ElemDesc].Size, 0);
    end;
    Inc(I);
    Item := Tree^.Nodes[Item].NextSibling;
  end;
  Emit($C3);                             { ret }
  Land(Skip);
  InitThunk[InitCount] := Start;
  Inc(InitCount);
end;

{ п╒п╦п©я√пЇп╬п╡п╟пҐп╟ я│я┌п╟п╩п╟-п╡п╨п╟пЇя√п╡пҐп╦п╨: `const D: PChar = 'abc'`.

  п°п╣я┘п╟пҐя√пЇп╪ я┌п╬п╧ я│п╟п╪п╦п╧, я┴п╬ я┐ я│я┌п╟п╩п╬пЁп╬ п╪п╟я│п╦п╡я┐: я│п╩п╬я┌ я┐ я│я┌п╟я┌п╦я┤пҐя√п╧ п╬п╠п╩п╟я│я┌я√
  п©п╩я▌я│ init-пЇп╟п©п╦я│, я▐п╨п╦п╧ п╨п╩п╟пЄп╣ я┌я┐пЄп╦ п╟пЄя─п╣я│я┐ я─я▐пЄп╨п╟ пЇ п©я┐п╩я┐. п═я▐пЄп╬п╨ пІп╦п╡п╣
  п╡ п©я┐п╩я√, я│я┌п╟п╩п╟ п╩п╦я┬п╣ я┌я─п╦п╪п╟я■ пҐп╟ пҐя▄п╬пЁп╬ п╡п╨п╟пЇя√п╡пҐп╦п╨. }
procedure DeclareConstPointer(Name: TAstNodeId; D: LongInt;
  Value: TAstNodeId);
var
  Symbol: TSymbol;
  Skip, Start, Slots: LongInt;
begin
  if InitCount >= MaxInitThunks then
  begin
    Fail(ceTooLarge, Name);
    Exit;
  end;
  if TakenInModule(Name) and (Current < 0) then
  begin
    Fail(ceDuplicateName, Name);
    Exit;
  end;
  Slots := (Descs[D].Size + 7) div 8;
  Inc(GlobalSlots, Slots);
  if GlobalSlots * 8 > GlobalLimit then
  begin
    Fail(ceTooLarge, Name);
    Exit;
  end;
  Symbol := BlankSymbol;
  Symbol.TypeId := ttNone;
  Symbol.Desc := D;
  Symbol.Place := plGlobal;
  Symbol.Displacement := -8 * GlobalSlots;
  Symbol.ReadOnly := True;
  if Current >= 0 then
    AddLocal(Name, Symbol)
  else
    AddGlobal(Name, Symbol);
  Skip := Jump($E9, 0);
  Start := Size;
  ExpressionForDesc(Value, D);
  if Failure = ceNone then
    EmitStore(ttInt64, plGlobal, Symbol.Displacement, 0);
  Emit($C3);                             { ret }
  Land(Skip);
  InitThunk[InitCount] := Start;
  Inc(InitCount);
end;

{ const-я│п╣п╨я├я√я▐: п╩п╦я┬п╣ я│я┌п╟п╩я√ п╠п╣пЇ я┌п╦п©я┐, пЇпҐп╟я┤п╣пҐпҐя▐ я▐п╨п╦я┘ п╬п╠я┤п╦я│п╩я▌я■я┌я▄я│я▐ п©я─п╦ пЇп╠п╦я─п╟пҐпҐя√. }
{ Стала-рядок: `const M = 'abc'` без типу і `const M: ShortString = 'abc'`.

  Розкладка та сама, що в змінної ShortString (256 байтів: [0] - довжина,
  [1..255] - байти), тож `Length`, `M[i]`, `WriteLn` і передача в
  `const ShortString` працюють без окремих гілок: символ - звичайна глобальна
  змінна, лише ReadOnly. Значення лягає тим самим init-записом, що копіює
  блок сталої з пулу (`rep movsb`), - як елемент сталої-масиву рядків.

  Межа: AnsiString-стала (`{$H+}` або явний тип) лишається відмовою - це
  виключений тип підмножини (compat/excluded_ansistring.pas). }
procedure DeclareConstShortString(Name: TAstNodeId; D: LongInt;
  Value: TAstNodeId);
var
  Symbol: TSymbol;
  StrNode: TAstNodeId;
  Skip, Start, Slots, Offset: LongInt;
begin
  StrNode := Value;
  while (StrNode >= 0) and (Tree^.Nodes[StrNode].Kind = akExpression) do
    StrNode := Tree^.Nodes[StrNode].LastChild;
  if (StrNode < 0) or (Tree^.Nodes[StrNode].Kind <> akStringLiteral) then
  begin
    Fail(ceTypeMismatch, Value);
    Exit;
  end;
  if InitCount >= MaxInitThunks then
  begin
    Fail(ceTooLarge, Name);
    Exit;
  end;
  if TakenInModule(Name) and (Current < 0) then
  begin
    Fail(ceDuplicateName, Name);
    Exit;
  end;
  Slots := (Descs[D].Size + 7) div 8;
  Inc(GlobalSlots, Slots);
  if GlobalSlots * 8 > GlobalLimit then
  begin
    Fail(ceTooLarge, Name);
    Exit;
  end;
  Symbol := BlankSymbol;
  Symbol.TypeId := ttNone;
  Symbol.Desc := D;
  Symbol.Place := plGlobal;
  Symbol.Displacement := -8 * GlobalSlots;
  Symbol.ReadOnly := True;
  if Current >= 0 then
    AddLocal(Name, Symbol)
  else
    AddGlobal(Name, Symbol);
  Skip := Jump($E9, 0);
  Start := Size;
  EmitAddress(plGlobal, Symbol.Displacement, 0);
  Emit3($48, $89, $C7);                  { mov rdi, rax: адреса змінної }
  Offset := PoolAddShortString(StrNode);
  if Failure = ceNone then
    LoadPoolAddress(Offset, StrNode);    { rax: блок сталої з пулу }
  Emit3($48, $89, $C6);                  { mov rsi, rax }
  Emit($B9);                             { mov ecx, розмір блоку }
  EmitNumber(Descs[D].Size, 4);
  Emit2($F3, $A4);                       { rep movsb }
  Emit($C3);                             { ret }
  Land(Skip);
  InitThunk[InitCount] := Start;
  Inc(InitCount);
end;

procedure DeclareConstants(Section: TAstNodeId);
var
  Declaration, Name, Value: TAstNodeId;
  Symbol: TSymbol;
  E, Typed: TExpr;
  ConstType: TTypeId;
  D: LongInt;
begin
  Declaration := Tree^.Nodes[Section].FirstChild;
  while (Declaration >= 0) and (Failure = ceNone) do
  begin
    Name := Tree^.Nodes[Declaration].FirstChild;
    Value := Tree^.Nodes[Declaration].LastChild;
    ConstType := ttNone;
    { п║я┌п╟п╩п╦п╧ п╪п╟я│п╦п╡: я┌п╦п©-п╪п╟я│п╦п╡ п©я√я│п╩я▐ я√п╪п╣пҐя√ п╧ п╠я√п╩я▄я┬п╣ п╬пЄпҐп╬пЁп╬ п╡п╦я─п╟пЇя┐. }
    if (Name >= 0) and (Tree^.Nodes[Name].NextSibling >= 0) and
       IsTypeNodeKind(Tree^.Nodes[Tree^.Nodes[Name].NextSibling].Kind) then
    begin
      D := ResolveType(Tree^.Nodes[Name].NextSibling);
      { ShortString - теж dkArray (0..255 of Char), але стала в нього лягає
        одним 256-байтовим блоком, а не списком із 256 елементів. }
      if (D >= 0) and Descs[D].ShortStr then
      begin
        DeclareConstShortString(Name, D, Value);
        Declaration := Tree^.Nodes[Declaration].NextSibling;
        Continue;
      end;
      if (D >= 0) and (Descs[D].Kind = dkArray) then
      begin
        DeclareConstArray(Name, Tree^.Nodes[Name].NextSibling, D);
        Declaration := Tree^.Nodes[Declaration].NextSibling;
        Continue;
      end;
    end;
    { п╒п╦п©я√пЇп╬п╡п╟пҐп╟ п╨п╬пҐя│я┌п╟пҐя┌п╟ `C: T = v` пЇя√ я│п╨п╟п╩я▐я─пҐп╦п╪ T ({$J-}: п╩п╦я┬п╣ я┤п╦я┌п╟пҐпҐя▐). }
    if (Name >= 0) and (Value <> Name) and
       (Tree^.Nodes[Name].NextSibling >= 0) and
       (Tree^.Nodes[Name].NextSibling <> Value) and
       (Tree^.Nodes[Tree^.Nodes[Name].NextSibling].NextSibling = Value) then
    begin
      { п╒п╦п©я√пЇп╬п╡п╟пҐп╟ я│я┌п╟п╩п╟-п╡п╨п╟пЇя√п╡пҐп╦п╨ пҐп╟ я─я▐пЄп╬п╨: `const D: PChar = 'abc'`. }
      D := ResolveType(Tree^.Nodes[Name].NextSibling);
      if (D >= 0) and IsPointerDesc(D) and (Descs[D].Target = Ord(ttChar)) then
      begin
        DeclareConstPointer(Name, D, Value);
        Declaration := Tree^.Nodes[Declaration].NextSibling;
        Continue;
      end;
      ConstType := TypeOfNode(Tree^.Nodes[Name].NextSibling);
      if ConstType = ttNone then
      begin
        { п÷п╣я─п╣п╩я√п╨ пҐп╣ п╪п╟я■ п╡п╩п╟я│пҐп╬пЁп╬ TTypeId - п╡я√пҐ пІп╦п╡п╣ п╡ пЄп╣я│п╨я─п╦п©я┌п╬я─я√.
          п▒п╣я─п╣п╪п╬ я│п╨п╟п╩я▐я─пҐп╦п╧ я┌п╦п©, п©я√пЄ я▐п╨п╦п╪ п©п╣я─п╣п╩я√п╨ пЇп╠п╣я─я√пЁп╟я■я┌я▄я│я▐, я√пҐп╟п╨я┬п╣
          `const X: TEnum = stOk` п©п╟пЄп╟п╩п╬ я▐п╨ ceUnsupported. п²п╟ я├я▄п╬п╪я┐
          я│я┌п╬я▐п╩п╦ я┬я√я│я┌я▄ п╪п╬пЄя┐п╩я√п╡ я▐пЄя─п╟ (wsm.bootinfo, wsm.desktop,
          wsm.hwreport, wsm.kernel_hw, wsm.kernel_input,
          wsm.boot_desktop).

          п╒п╣ я│п╟п╪п╣ пЇ я√п╪п╣пҐп╬п╡п╟пҐп╦п╪ я│п╨п╟п╩я▐я─п╬п╪ `TStatus = type Byte`: я┐ пҐя▄п╬пЁп╬
          я┌п╣пІ пҐп╣п╪п╟я■ п╡п╩п╟я│пҐп╬пЁп╬ TTypeId, п╩п╦я┬п╣ пЄп╣я│п╨я─п╦п©я┌п╬я─ dkScalar. п▒п╣пЇ я├я√я■я≈
          пЁя√п╩п╨п╦ `const Ok: TStatus = 0` п©п╟пЄп╟п╩п╬ я┌п╦п╪ я│п╟п╪п╦п╪ ceUnsupported
          пҐп╟ п©п╣я─я┬п╬п╪я┐ пІ я─я▐пЄп╨я┐ я┌п╦я┘ я│п╟п╪п╦я┘ я┬п╣я│я┌п╦ п╪п╬пЄя┐п╩я√п╡. }
        D := ResolveType(Tree^.Nodes[Name].NextSibling);
        if (D >= 0) and (Descs[D].Kind in [dkEnum, dkScalar]) then
          ConstType := ScalarOf(D);
      end;
      if ConstType = ttNone then
      begin
        Fail(ceUnsupported, Declaration);
        Exit;
      end;
      Tree^.Nodes[Name].NextSibling := Value;     { пЄп╟п╩я√ я▐п╨ пЇп╡п╦я┤п╟п╧пҐп╟ я│я┌п╟п╩п╟ }
    end;
    if (Name < 0) or (Value = Name) or
       (Tree^.Nodes[Name].NextSibling <> Value) or
       (Tree^.Nodes[Name].Kind <> akIdentifier) or
       (Tree^.Nodes[Value].Kind <> akExpression) then
    begin
      Fail(ceUnsupported, Declaration);
      Exit;
    end;
    { Стала-рядок без типу: у FPC mode `const M = 'abc'` дає ShortString. }
    if IsShortStringLiteralElement(Value) then
    begin
      DeclareConstShortString(Name, ShortStringDesc(Value), Value);
      Declaration := Tree^.Nodes[Declaration].NextSibling;
      Continue;
    end;
    if not TryConst(Value, E) then
    begin
      if Failure = ceNone then
        Fail(ceTypeMismatch, Value);
      Exit;
    end;
    if ConstType <> ttNone then
    begin
      Typed := ExprOfType(ConstType);
      Typed.IsConst := True;
      Typed.Value := E.Value;
      E := Typed;
    end;
    Symbol := BlankSymbol;
    Symbol.IsConst := True;
    Symbol.ConstExpr := E;
    if Current >= 0 then
      AddLocal(Name, Symbol)
    else
      AddGlobal(Name, Symbol);
    Declaration := Tree^.Nodes[Declaration].NextSibling;
  end;
end;

{ HasBody п╬пЁп╬п╩п╬я┬п╣пҐп╬ пҐп╦пІя┤п╣; пЇп╟пЁп╬п╩п╬п╡п╬п╨ п╪я┐я│п╦я┌я▄ пЇпҐп╟я┌п╦ п©я─п╬ я┌я√п╩п╬ п╡пІп╣ я┌я┐я┌. }
function HasBody(Routine: TAstNodeId): Boolean; forward;

{ пїп╦ я■ п╡ п©я√пЄп©я─п╬пЁя─п╟п╪я√ п╟я│п╣п╪п╠п╩п╣я─пҐп╣ я┌я√п╩п╬. п≈п╟пЁп╬я┌я√п╡п╨п╟ п╪я┐я│п╦я┌я▄ пЇпҐп╟я┌п╦ п╨п╬пҐп╡п╣пҐя├я√я▌
  п╡п╦п╨п╩п╦п╨я┐ пЄп╬ п©п╬я▐п╡п╦ я┌я√п╩п╟: Invoke я┤п╦я┌п╟я■ IsAsm. }
function HasAsmBody(Routine: TAstNodeId): Boolean;
var
  Child: TAstNodeId;
begin
  HasAsmBody := False;
  Child := Tree^.Nodes[Routine].FirstChild;
  while Child >= 0 do
  begin
    if Tree^.Nodes[Child].Kind = akAssemblerStatement then
      Exit(True);
    Child := Tree^.Nodes[Child].NextSibling;
  end;
end;

{ п·пЁп╬п╩п╬я┬я┐я■ п©я√пЄп©я─п╬пЁя─п╟п╪я┐ п╡ я┌п╟п╠п╩п╦я├я√ Routines, пҐп╣ пЁп╣пҐп╣я─я┐я▌я┤п╦ я┌я√п╩п╟: Position = -1,
  п╟пЄя─п╣я│я┐ п©п╬я│я┌п╟п╡п╦я┌я▄ п©я─п╬я┘я√пЄ я┌я√п╩. п▓п╦п╨п╩п╦п╨п╟я■я┌я▄я│я▐ пЄп╡я√я┤я√ - п©я─п╬я┘п╬пЄп╬п╪ пЇп╟пЁп╬п╩п╬п╡п╨я√п╡
  (я┴п╬п╠ п╡п╦п╨п╩п╦п╨ п©я√пЄп©я─п╬пЁя─п╟п╪п╦, п╬пЁп╬п╩п╬я┬п╣пҐп╬я≈ пҐп╦пІя┤п╣, п╪п╟п╡ п╨я┐пЄп╦ п╡п╦п©я─п╟п╡п╦я┌п╦я│я▄) я√
  п©я─п╬я┘п╬пЄп╬п╪ я┌я√п╩. }
function DeclareRoutineHeader(Node: TAstNodeId; var FrameSlots: LongInt): LongInt;
var
  Name, Child, Part, TypeNode: TAstNodeId;
  Count, Operation, Open, I: LongInt;
  D: LongInt;
  IsForwardDecl: Boolean;
  IsCdecl: Boolean;
  ForwardOffset, ForwardLength: LongInt;
begin
  DeclareRoutineHeader := -1;
  Name := Tree^.Nodes[Node].FirstChild;
  if (Name < 0) or (Tree^.Nodes[Name].Kind <> akIdentifier) or
     (TokenAfter(Name) = tkDot) then
  begin
    Fail(ceUnsupported, Node);
    Exit;
  end;
  IsForwardDecl := (Tree^.Nodes[Node].Value and KISTOCHKA_ROUTINE_FORWARD) <> 0;
  { п╒я√п╩п╬ п©я√пЄп©я─п╬пЁя─п╟п╪п╦, я─п╟пҐя√я┬п╣ п╬пЁп╬п╩п╬я┬п╣пҐп╬я≈ forward, я√ я┌я√п╩п╬, я┤п╦п╧ пЇп╟пЁп╬п╩п╬п╡п╬п╨ я┐пІп╣
    пЇп╟я─п╣я■я│я┌я─я┐п╡п╟п╡ п©я─п╬я┘я√пЄ пЇп╟пЁп╬п╩п╬п╡п╨я√п╡, пЇп╟п╧п╪п╟я▌я┌я▄ пҐп╟я▐п╡пҐп╦п╧ я│п╩п╬я┌. п║п©я─п╟п╡пІпҐя√п╧ пЄя┐п╠п╩я▄
    я√п╪п╣пҐя√ п╪п╟я■ я√пҐя┬п╦п╧ п╡я┐пЇп╬п╩-п╡п╩п╟я│пҐп╦п╨, я┌п╬пІ я│я▌пЄп╦ пҐп╣ п©п╬я┌я─п╟п©п╩я▐я■. }
  NameSpan(Name, ForwardOffset, ForwardLength);
  Current := FindOwnRoutine(ForwardOffset, ForwardLength);
  if (Current >= 0) and not IsForwardDecl and
     (Routines[Current].IsForward or (Routines[Current].StubNode = Node)) then
  begin
    { п║п╩п╬я┌ пЇп╟пЁп╬я┌я√п╡п╨п╦ п╡пІп╣ я■ - п╩п╦я┬п╣ пЇп╟п©п╬п╡пҐя▌я■п╪п╬ п╧п╬пЁп╬. }
  end
  else
  begin
    if TakenInModule(Name) then
    begin
      Fail(ceDuplicateName, Name);
      Exit;
    end;
    { п°п╣пІп╟ п©п╣я─п╣п╡я√я─я▐я■я┌я▄я│я▐ п╩п╦я┬п╣ я┌я┐я┌, пЄп╣ я│п©я─п╟п╡пЄя√ п╡п╦пЄя√п╩я▐я▌я┌я▄ пҐп╬п╡п╦п╧ я│п╩п╬я┌:
      п©п╬п╡я┌п╬я─пҐп╦п╧ пЇп╟я┘я√пЄ я┐ пҐп╟я▐п╡пҐя┐ пЇп╟пЁп╬я┌я√п╡п╨я┐ (п©я─п╬я┘я√пЄ я┌я√п╩ п©я√я│п╩я▐ п©я─п╬я┘п╬пЄя┐
      пЇп╟пЁп╬п╩п╬п╡п╨я√п╡) пҐп╬п╡п╬пЁп╬ пЇп╟п©п╦я│я┐ пҐп╣ я─п╬п╠п╦я┌я▄, я√ п╡я√пЄя┘п╦п╩я▐я┌п╦ п╧п╬пЁп╬ п╬пЇпҐп╟я┤п╟п╩п╬ п╠
      п╡я┌я─п╟я┌п╦я┌п╦ я▌пҐя√я┌ я√пЇ я─я√п╡пҐп╬ 256 п©я√пЄп©я─п╬пЁя─п╟п╪п╟п╪п╦. }
    if RoutineCount - ModuleRoutineStart >= KISTOCHKA_MAX_ROUTINES then
    begin
      Fail(ceTooLarge, Node);
      Exit;
    end;
    if RoutineCount >= KISTOCHKA_MAX_TOTAL_ROUTINES then
    begin
      Fail(ceTooLarge, Node);
      Exit;
    end;
    Current := RoutineCount;
    Inc(RoutineCount);
  end;
  NameAddress(Name, Routines[Current].Offset, Routines[Current].Length);
  Routines[Current].Module := CompilingModule;
  { п╒я√п╩п╟ я┴п╣ пҐп╣п╪п╟: п╟пЄя─п╣я│я┐ п©п╬я│я┌п╟п╡п╦я┌я▄ п©я─п╬я┘я√пЄ я┌я√п╩. }
  Routines[Current].Position := -1;
  { п≈п╟пЁп╬п╩п╬п╡п╬п╨ п╡ interface п╠п╣пЇ я┌я√п╩п╟ - я┌п╟п╨п╟ я│п╟п╪п╟ п╬п╠я√я├я▐пҐп╨п╟, я▐п╨ forward. }
  Routines[Current].IsForward := IsForwardDecl or not HasBody(Node);
  Routines[Current].StubNode := Node;
  Routines[Current].IsFunction :=
    Tree^.Nodes[Node].OperatorCode = Ord(tkFunction);
  Routines[Current].ResultType := ttNone;
  Routines[Current].ResultDesc := 0;
  Routines[Current].ParameterCount := 0;
  { п п╬пҐп╡п╣пҐя├я√я▌ п╡п╦п╨п╩п╦п╨я┐ пЇп╟пЁп╬я┌я√п╡п╨п╟ п╪я┐я│п╦я┌я▄ пЇпҐп╟я┌п╦ пЄп╬ п©п╬я▐п╡п╦ я┌я√п╩п╟: Invoke я┤п╦я┌п╟я■ IsAsm. }
  Routines[Current].IsAsm := HasAsmBody(Node);
  { stdcall я√ export п╩п╦я┬п╟я▌я┌я▄я│я▐ п╡я√пЄп╪п╬п╡п╬я▌: я├п╣ я√пҐя┬п╦п╧ ABI п╟п╠п╬ п╪п╟пҐр▒п╩я√пҐпЁ я√п╪п╣пҐ.
    cdecl я─п╬пЇп╠п╦я─п╟я■п╪п╬ пҐп╦пІя┤п╣, п╨п╬п╩п╦ п╡пІп╣ п╡я√пЄп╬п╪п╦п╧ п©я√пЄп©п╦я│. }
  IsCdecl := (Tree^.Nodes[Node].Value and KISTOCHKA_ROUTINE_CDECL) <> 0;
  if (Tree^.Nodes[Node].Value and
      (KISTOCHKA_ROUTINE_STDCALL or KISTOCHKA_ROUTINE_EXPORT)) <> 0 then
    Fail(ceUnsupported, Node);

  { п║п©п╣я─я┬я┐ п©п╬я─п╟я┘я┐п╡п╟я┌п╦ п©п╟я─п╟п╪п╣я┌я─п╦: п╡я√пЄ я≈я┘ п╨я√п╩я▄п╨п╬я│я┌я√ пЇп╟п╩п╣пІп╟я┌я▄ пЇп╪я√я┴п╣пҐпҐя▐. }
  Child := Tree^.Nodes[Name].NextSibling;
  while (Child >= 0) and (Tree^.Nodes[Child].Kind = akParameter) do
  begin
    if Tree^.Nodes[Child].Value = KISTOCHKA_PARAM_UNTYPED then
    begin
      Fail(ceUnsupported, Child);       { пҐп╣я┌п╦п©я√пЇп╬п╡п╟пҐп╦п╧ п©п╟я─п╟п╪п╣я┌я─ }
      Exit;
    end;
    Operation := Tree^.Nodes[Child].OperatorCode;
    { out пЄя√я■ я▐п╨ var: п©п╣я─п╣пЄп╟я┤п╟ пЇп╟ п©п╬я│п╦п╩п╟пҐпҐя▐п╪, п╠п╣пЇ п©п╣я─п╣п╡я√я─п╨п╦ п©п╬я┤п╟я┌п╨п╬п╡п╬пЁп╬ пЇпҐп╟я┤п╣пҐпҐя▐. }
    if Operation = Ord(tkOut) then
      Operation := Ord(tkVar);
    TypeNode := Tree^.Nodes[Child].LastChild;
    { п▓я√пЄп╨я─п╦я┌п╦п╧ п╪п╟я│п╦п╡ я┐ п©п╟я─п╟п╪п╣я┌я─я√: п╠я┐пЄя▄-я▐п╨п╦п╧ я─п╣пІп╦п╪ (пЇпҐп╟я┤п╣пҐпҐя▐, const, var,
      out) п╬пЇпҐп╟я┤п╟я■ я┌п╣ я│п╟п╪п╣, я┴п╬ п╧ я┐ FPC - п©п╣я─п╣пЄп╟я■я┌я▄я│я▐ п╡п╨п╟пЇя√п╡пҐп╦п╨ пҐп╟ пЄп╟пҐя√
      п╡п╦п╨п╩п╦п╨п╟я┤п╟, я┌п╬пІ п╬п╨я─п╣п╪п╬я≈ я│п╣п╪п╟пҐя┌п╦п╨п╦ пҐп╣п╪п╟я■. }
    if (Tree^.Nodes[TypeNode].Kind = akArrayType) and
       (Tree^.Nodes[TypeNode].Value = KISTOCHKA_ARRAY_OPEN) then
    begin
      D := OpenArrayDesc(TypeNode);
      if D < 0 then
        Exit;
      { var/const/out пЄп╩я▐ п╡я√пЄп╨я─п╦я┌п╬пЁп╬ п╪п╟я│п╦п╡я┐ п╬пЇпҐп╟я┤п╟я▌я┌я▄ я┌п╣ я│п╟п╪п╣, я┴п╬ п╧ я┐ FPC:
        п©п╣я─п╣пЄп╟я■я┌я▄я│я▐ п╡п╨п╟пЇя√п╡пҐп╦п╨ пҐп╟ пЄп╟пҐя√ п╡п╦п╨п╩п╦п╨п╟я┤п╟, я┌п╬пІ п╬п╨я─п╣п╪п╬я≈ я│п╣п╪п╟пҐя┌п╦п╨п╦
        пҐп╣п╪п╟я■ - п©я─п╦п╧п╪п╟я■п╪п╬ п╠я┐пЄя▄-я▐п╨п╦п╧ я─п╣пІп╦п╪. }
    end
    else
    begin
      D := ResolveType(TypeNode);
      if (D < 0) or
         ((Operation <> Ord(tkIdentifier)) and (Operation <> Ord(tkConst)) and
          (Operation <> Ord(tkVar))) or
         ((Descs[D].Kind in [dkArray, dkRecord]) and
          (Operation <> Ord(tkVar)) and (Operation <> Ord(tkConst))) then
      begin
        Fail(ceUnsupported, Child);
        Exit;
      end;
    end;
    Part := Tree^.Nodes[Child].FirstChild;
    while (Part >= 0) and (Part <> TypeNode) do
    begin
      Count := Routines[Current].ParameterCount;
      if Count >= KISTOCHKA_MAX_PARAMETERS then
      begin
        Fail(ceTooLarge, Part);
        Exit;
      end;
      Routines[Current].ByReference[Count] :=
        (Operation = Ord(tkVar)) or
        ((Operation = Ord(tkConst)) and
         (Descs[D].Kind in [dkArray, dkRecord]));
      Routines[Current].ParamReadOnly[Count] := Operation = Ord(tkConst);
      Routines[Current].ParameterDesc[Count] := D;
      Inc(Routines[Current].ParameterCount);
      Part := Tree^.Nodes[Part].NextSibling;
    end;
    Child := Tree^.Nodes[Child].NextSibling;
  end;

  { п÷я─п╦я┘п╬п╡п╟пҐя√ пЄп╬п╡пІп╦пҐп╦ п╡я√пЄп╨я─п╦я┌п╦я┘ п╪п╟я│п╦п╡я√п╡ пЄп╬п©п╦я│я┐я■п╪п╬ п╡ п╨я√пҐп╣я├я▄ я│п©п╦я│п╨я┐: я┌п╟п╨
    пЇп╪я√я┴п╣пҐпҐя▐ я√п╪п╣пҐп╬п╡п╟пҐп╦я┘ п©п╟я─п╟п╪п╣я┌я─я√п╡ пҐп╣ пЇя│я┐п╡п╟я▌я┌я▄я│я▐, п╟ п©п╬я─я▐пЄп╬п╨ я│п╩п╬я┌я√п╡
    пЇп╠я√пЁп╟я■я┌я▄я│я▐ пЇ п©п╬я─я▐пЄп╨п╬п╪ п©п╬я┬я┌п╬п╡я┘я√п╡ я┐ п╡п╦п╨п╩п╦п╨я┐. }
  Count := Routines[Current].ParameterCount;
  Routines[Current].NamedCount := Count;
  Open := 0;
  for I := 0 to Count - 1 do
  begin
    Routines[Current].HiddenOf[I] := -1;
    if IsOpenArrayDesc[Routines[Current].ParameterDesc[I]] then
    begin
      if Count + Open >= KISTOCHKA_MAX_PARAMETERS then
      begin
        Fail(ceTooLarge, Node);
        Exit;
      end;
      Routines[Current].HiddenOf[I] := Count + Open;
      Inc(Open);
    end;
  end;
  for I := Count to Count + Open - 1 do
  begin
    Routines[Current].ByReference[I] := False;
    Routines[Current].ParamReadOnly[I] := True;
    Routines[Current].ParameterDesc[I] := Ord(ttLongInt);
  end;
  Routines[Current].ParameterCount := Count + Open;

  if Routines[Current].IsFunction then
  begin
    D := ResolveType(Child);
    if (D < 0) or
       ((Descs[D].Kind = dkArray) and not Descs[D].ShortStr) then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    Routines[Current].ResultType := StoreType(D);
    Routines[Current].ResultDesc := D;
    { п≈п╟п©п╦я│ я√ ShortString п©п╬п╡п╣я─я┌п╟я▌я┌я▄я│я▐ п©я─п╦я┘п╬п╡п╟пҐп╦п╪ п╡п╨п╟пЇя√п╡пҐп╦п╨п╬п╪: п╡я√пҐ п╩п╣пІп╦я┌я▄
      я┐ я─п╟п╪я├я√ я▐п╨ я┴п╣ п╬пЄп╦пҐ п╟я─пЁя┐п╪п╣пҐя┌, я┌п╬пІ п╬п╨я─п╣п╪п╬пЁп╬ я│п╩п╬я┌п╟ я─п╣пЇя┐п╩я▄я┌п╟я┌я┐ пҐп╣ п©п╬я┌я─я√п╠пҐп╬. }
    Routines[Current].ResultByRef := (Descs[D].Kind = dkRecord) or
      ((Descs[D].Kind = dkArray) and Descs[D].ShortStr);
    Child := Tree^.Nodes[Child].NextSibling;
    if Routines[Current].ResultByRef then
    begin
      FrameSlots := 0;
      ResultSlot := 0;
    end
    else
    begin
      FrameSlots := 1;
      ResultSlot := -8;
    end;
  end;
  { cdecl - я├п╣ System V, п╟ п я√я│я┌п╬я┤п╨п╟ п╡пІп╣ п©п╣я─п╣пЄп╟я■ п╟я─пЁя┐п╪п╣пҐя┌ i я┐ rdi, rsi, rdx,
    rcx, r8, r9 я√ п©п╬п╡п╣я─я┌п╟я■ rax, я┌п╬п╠я┌п╬ пЄп╩я▐ я│п╨п╟п╩я▐я─пҐп╦я┘ я√ п╡п╨п╟пЇя√п╡пҐп╦п╨п╬п╡п╦я┘ п©я√пЄп©п╦я│я√п╡
    п╨п╬пҐп╡п╣пҐя├я√я▐ пЇп╠я√пЁп╟я■я┌я▄я│я▐. п≈п╟п©п╦я│п╦ пЇп╟ пЇпҐп╟я┤п╣пҐпҐя▐п╪, я─п╣пЇя┐п╩я▄я┌п╟я┌-пЇп╟п©п╦я│ я√ п©п╬пҐп╟пЄ я┬я√я│я┌я▄
    п©п╟я─п╟п╪п╣я┌я─я√п╡ я√пЄя┐я┌я▄ я√пҐя┬п╦п╪ я┬п╩я▐я┘п╬п╪, я┌п╬п╪я┐ я┌п╟п╪ п╩п╦я┬п╟я■п╪п╬ п╡я√пЄп╪п╬п╡я┐. }
  if IsCdecl then
  begin
    if Routines[Current].ParameterCount > KISTOCHKA_CDECL_MAX_REGISTERS then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
    for Count := 0 to Routines[Current].ParameterCount - 1 do
      if (Descs[Routines[Current].ParameterDesc[Count]].Kind = dkRecord) and
         not Routines[Current].ByReference[Count] then
      begin
        Fail(ceUnsupported, Node);
        Exit;
      end;
    if Routines[Current].ResultByRef then
    begin
      Fail(ceUnsupported, Node);
      Exit;
    end;
  end;
  DeclareRoutineHeader := Current;
end;

{ п÷п╬п╡п╣я─пҐя┐я┌п╦ п╩п╬п╨п╟п╩я▄пҐя√ п╠п╟я┌я▄п╨п╟ п©я√я│п╩я▐ п╨п╬п╪п©я√п╩я▐я├я√я≈ п╡п╨п╩п╟пЄп╣пҐп╬я≈ п©я√пЄп©я─п╬пЁя─п╟п╪п╦:
  п╡п╨п╩п╟пЄп╣пҐп╟ п©п╦я│п╟п╩п╟ п╡ я┌п╬п╧ я│п╟п╪п╦п╧ пЁп╩п╬п╠п╟п╩я▄пҐп╦п╧ Locals пЇ пҐя┐п╩я▐. }
procedure RestoreStaticFrame(Routine: LongInt);
var
  I, K: LongInt;
begin
  I := Routines[Routine].Level;
  for K := 0 to StaticFrames[I].Count - 1 do
    Locals[K] := StaticFrames[I].Locals[K];
end;

{ п≈п╟п©п╟п╪'я▐я┌п╟я┌п╦ п╩п╬п╨п╟п╩я▄пҐя√ п╠п╟я┌я▄п╨п╟ пҐп╟ я┤п╟я│ п╨п╬п╪п©я√п╩я▐я├я√я≈ п╡п╨п╩п╟пЄп╣пҐп╬я≈ п©я√пЄп©я─п╬пЁя─п╟п╪п╦. }
procedure SaveStaticFrame(Routine, Node: LongInt);
var
  I, K: LongInt;
begin
  I := Routines[Routine].Level;
  if I >= KISTOCHKA_MAX_STATIC_DEPTH then
  begin
    Fail(ceTooLarge, Node);
    Exit;
  end;
  StaticFrames[I].Count := LocalCount;
  StaticFrames[I].Routine := Routine;
  for K := 0 to LocalCount - 1 do
    StaticFrames[I].Locals[K] := Locals[K];
end;

procedure CompileRoutine(Node: TAstNodeId);
var
  Name, Child, Part, TypeNode, Body: TAstNodeId;
  I, Count, FrameSlots, Operation, SavedCurrent, SavedLocalCount: LongInt;
  SavedNesting, SavedResultSlot: LongInt;
  Symbol: TSymbol;
  D: LongInt;
  IsForwardDecl: Boolean;
begin
  LocalCount := 0;
  LoopCount := 0;
  LoopNest := 0;
  BreakCount := 0;
  ContinueCount := 0;
  FrameSlots := 0;
  AsmRoutine := False;
  Body := -1;
  Current := DeclareRoutineHeader(Node, FrameSlots);
  if (Failure <> ceNone) or (Current < 0) then
  begin
    Current := -1;
    Exit;
  end;
  { п═я√п╡п╣пҐя▄ п╡п╨п╩п╟пЄп╣пҐп╬я│я┌я√ п╡я√пЄп╬п╪п╦п╧ п╩п╦я┬п╣ я┌я┐я┌: пЇп╟пЁп╬п╩п╬п╡п╨п╦ п╪п╬пЄя┐п╩я▐ п╬пЁп╬п╩п╬я┬я┐я■
    п╬п╨я─п╣п╪п╦п╧ п©я─п╬я┘я√пЄ, п╟ п╡п╨п╩п╟пЄп╣пҐя√ - я├п╣п╧. }
  Routines[Current].Level := NestingLevel;
  if NestingLevel > 0 then
    Routines[Current].ParentRoutine := StaticFrames[NestingLevel - 1].Routine
  else
    Routines[Current].ParentRoutine := -1;
  Routines[Current].StaticLinkSlot := 0;
  Name := Tree^.Nodes[Node].FirstChild;
  IsForwardDecl := (Tree^.Nodes[Node].Value and KISTOCHKA_ROUTINE_FORWARD) <> 0;
  if IsForwardDecl then
  begin
    { п⌡п╦я┬п╣ пЇп╟пЁп╬п╩п╬п╡п╬п╨: п╨п╬пЄ я√ п╩п╬п╨п╟п╩я▄пҐя√ пЇ'я▐п╡п╩я▐я┌я▄я│я▐ я─п╟пЇп╬п╪ я√пЇ я┌я√п╩п╬п╪. }
    LocalCount := 0;
    Current := -1;
    Exit;
  end;
  { п▓п╨п╩п╟пЄп╣пҐп╟ п©я√пЄп©я─п╬пЁя─п╟п╪п╟ я┌я─п╦п╪п╟я■ п╡ я─п╟п╪я├я√ п╩п╟пҐп╨я┐ пҐп╟ я─п╟п╪п╨я┐ п╠п╟я┌я▄п╨п╟: п╬пЄп╦пҐ
    п╡п╬я│я▄п╪п╦п╠п╟п╧я┌п╬п╡п╦п╧ я│п╩п╬я┌ п©п╣я─п╣пЄ пЇп╪я√пҐпҐп╦п╪п╦. }
  if NestingLevel > 0 then
  begin
    Inc(FrameSlots);
    if FrameSlots * 8 > MaxFrame then
    begin
      Fail(ceTooLarge, Node);
      Exit;
    end;
    Routines[Current].StaticLinkSlot := -8 * FrameSlots;
  end;
  { п·я│я┌п╟пҐпҐя√п╧ п╟я─пЁя┐п╪п╣пҐя┌ п╩п╣пІп╦я┌я▄ пҐп╟п╧п╠п╩п╦пІя┤п╣: [rbp+16]. }
  Count := 0;
  Part := Tree^.Nodes[Name].NextSibling;
  while (Part >= 0) and (Tree^.Nodes[Part].Kind = akParameter) do
  begin
    Operation := Tree^.Nodes[Part].OperatorCode;
    TypeNode := Tree^.Nodes[Part].LastChild;
    if (Tree^.Nodes[TypeNode].Kind = akArrayType) and
       (Tree^.Nodes[TypeNode].Value = KISTOCHKA_ARRAY_OPEN) then
      D := OpenArrayDesc(TypeNode)
    else
      D := ResolveType(TypeNode);
    Body := Tree^.Nodes[Part].FirstChild;
    while (Body >= 0) and (Body <> TypeNode) and (Failure = ceNone) do
    begin
      I := 16 + 8 * (Routines[Current].ParameterCount - 1 - Count);
      Symbol := BlankSymbol;
      Symbol.TypeId := ScalarOf(D);
      Symbol.Desc := D;
      Symbol.Displacement := I;
      Symbol.Place := plFrame;
      { const-п╟пЁя─п╣пЁп╟я┌ я┤п╦я┌п╟я■п╪п╬ я┤п╣я─п╣пЇ п╡п╨п╟пЇя√п╡пҐп╦п╨, я▐п╨ var: я√пҐп╟п╨я┬п╣ я┌я√п╩п╬
        п╠п╣я─п╣ п╩п╬п╨п╟п╩я▄пҐя┐ п╨п╬п©я√я▌, я▐п╨п╬я≈ пҐя√я┘я┌п╬ пҐп╣ пЇп╟п©п╬п╡пҐя▌п╡п╟п╡. }
      if not IsOpenArrayDesc[D] then
        if (Operation = Ord(tkVar)) or (Operation = Ord(tkOut)) or
           ((Operation = Ord(tkConst)) and
            (Descs[D].Kind in [dkArray, dkRecord])) then
          Symbol.Place := plReference;
      Symbol.ReadOnly := Operation = Ord(tkConst);
      AddLocal(Body, Symbol);
      Inc(Count);
      Body := Tree^.Nodes[Body].NextSibling;
    end;
    Part := Tree^.Nodes[Part].NextSibling;
  end;
  Body := -1;
  Child := Tree^.Nodes[Name].NextSibling;
  while (Child >= 0) and (Tree^.Nodes[Child].Kind = akParameter) do
    Child := Tree^.Nodes[Child].NextSibling;
  if Routines[Current].IsFunction then
    Child := Tree^.Nodes[Child].NextSibling;

  while (Child >= 0) and (Failure = ceNone) do
  begin
    case Tree^.Nodes[Child].Kind of
      akVarSection: DeclareVariables(Child, FrameSlots);
      akConstSection: DeclareConstants(Child);
      akRoutineDeclaration:
        begin
          { п▓п╨п╩п╟пЄп╣пҐп╟ п©я√пЄп©я─п╬пЁя─п╟п╪п╟. п п╬п╪п©я√п╩я▌я■п╪п╬ я≈я≈ я┌я┐я┌, пЇп╠п╣я─я√пЁп╟я▌я┤п╦ я│я┌п╟пҐ
            п╠п╟я┌я▄п╨п╟: Current я√ LocalCount пЁп╩п╬п╠п╟п╩я▄пҐя√, я√ п╠п╣пЇ п╡я√пЄпҐп╬п╡п╩п╣пҐпҐя▐
            п╠п╟я┌я▄п╨п╬ п╡я┌я─п╟я┌п╦п╡ п╠п╦ п╡п╩п╟я│пҐя┐ я─п╟п╪п╨я┐.
            п≈п╟я┘п╬п©п╩п╣пҐпҐя▐ пЇп╪я√пҐпҐп╦я┘ пЇп╟ пЇпҐп╟я┤п╣пҐпҐя▐п╪ п©я─п╬я┘п╬пЄп╦я┌я▄ я┤п╣я─п╣пЇ я│я┌п╟я┌п╦я┤пҐя┐
            п╩п╟пҐп╨я┐; пҐп╣п©я√пЄя┌я─п╦п╪п╟пҐя√ п©п╬я│п╦п╩п╟п╩я▄пҐя√ п©п╟я─п╟п╪п╣я┌я─п╦ п╡я√пЄя┘п╦п╩я▐я■
            FindOuterSymbol, пҐп╣ п©п╣я─п╣я│я┌я─п╦п╠я┐я▌я┤п╦ я┤п╣я─п╣пЇ п╩п╣п╨я│п╦я┤пҐп╣ пЇп╟я┌я√пҐп╣пҐпҐя▐. }
          SavedCurrent := Current;
          SavedLocalCount := LocalCount;
          SavedResultSlot := ResultSlot;
          SaveStaticFrame(SavedCurrent, Child);
          if Failure = ceNone then
          begin
            SavedNesting := NestingLevel;
            NestingLevel := Routines[SavedCurrent].Level + 1;
            CompileRoutine(Child);
            NestingLevel := SavedNesting;
          end;
          { DeclareRoutineHeader п╡п╨п╩п╟пЄп╣пҐп╬я≈ я└я┐пҐп╨я├я√я≈ пЇп╪я√пҐя▌я■ пЁп╩п╬п╠п╟п╩я▄пҐп╦п╧
            ResultSlot. п÷я√я│п╩я▐ п©п╬п╡п╣я─пҐп╣пҐпҐя▐ п╠п╟я┌я▄п╨п╬ п╪п╟я■ пЇпҐп╬п╡я┐ п╠п╟я┤п╦я┌п╦ п╡п╩п╟я│пҐп╦п╧
            я│п╩п╬я┌ я─п╣пЇя┐п╩я▄я┌п╟я┌я┐, пЇп╬п╨я─п╣п╪п╟ п╨п╬п╩п╦ пЄп╦я┌п╦пҐп╟ п©п╬п╡п╣я─я┌п╟я■ пЇп╟п©п╦я│. }
          ResultSlot := SavedResultSlot;
          Current := SavedCurrent;
          if Failure = ceNone then
            RestoreStaticFrame(SavedCurrent);
          LocalCount := SavedLocalCount;
        end;
      akCompoundStatement: Body := Child;
      akAssemblerStatement:
        begin
          Body := Child;
          AsmRoutine := True;
        end;
    else
      Fail(ceUnsupported, Child);
    end;
    Child := Tree^.Nodes[Child].NextSibling;
  end;
  if Body < 0 then
    Fail(ceUnsupported, Node);
  if AsmRoutine then
  begin
    { п÷п╟я─п╟п╪п╣я┌я─п╦ п╟я│п╣п╪п╠п╩п╣я─пҐп╬я≈ п©я√пЄп©я─п╬пЁя─п╟п╪п╦ - п╩п╦я┬п╣ я│п╨п╟п╩я▐я─п╦ п╧ п╡п╨п╟пЇя√п╡пҐп╦п╨п╦ пЇп╟ пЇпҐп╟я┤п╣пҐпҐя▐п╪,
      пЄп╬ я┬п╣я│я┌п╦ (я─п╣пЁя√я│я┌я─п╦ System V); п╩п╬п╨п╟п╩я▄пҐп╦я┘ пЇп╪я√пҐпҐп╦я┘ п╠п╣пЇ я─п╟п╪п╨п╦ пҐп╣п╪п╟. }
    if Routines[Current].ParameterCount > 6 then
      Fail(ceUnsupported, Node);
    for I := 0 to Routines[Current].ParameterCount - 1 do
      if Routines[Current].ByReference[I] or
         not (Descs[Routines[Current].ParameterDesc[I]].Kind in
              [dkScalar, dkEnum, dkPointer]) then
        Fail(ceUnsupported, Node);
    if FrameSlots > Ord(Routines[Current].IsFunction) then
      Fail(ceUnsupported, Node);
    Routines[Current].IsAsm := True;
    { п├п╪п╣пҐп╟ п©п╟я─п╟п╪п╣я┌я─я√п╡ п╡ п╟я│п╣п╪п╠п╩п╣я─я√ - я─п╣пЁя√я│я┌я─п╦, п╟ пҐп╣ пЇп╪я√пҐпҐя√ я─п╟п╪п╨п╦. }
    LocalCount := 0;
  end;
  if Failure <> ceNone then
    Exit;

  { п░пЄя─п╣я│п╟ я┌я√п╩п╟ - я┌п╟п╪, пЄп╣ п©п╬я┤п╦пҐп╟я■я┌я▄я│я▐ п╨п╬пЄ, п╟ пҐп╣ я┌п╟п╪, пЄп╣ п©п╬я┤п╟п╡я│я▐ я─п╬пЇп╠я√я─:
    п╡п╨п╩п╟пЄп╣пҐя√ п©я√пЄп©я─п╬пЁя─п╟п╪п╦ п╣п╪я√я┌я┐я▌я┌я▄я│я▐ я─п╟пҐя√я┬п╣ пЇп╟ п©я─п╬п╩п╬пЁ п╠п╟я┌я▄п╨п╟. п├пҐп╟п╨я┬п╣ п╡п╦п╨п╩п╦п╨
    п╠п╟я┌я▄п╨п╟ я│я┌я─п╦п╠п╟п╡ п╠п╦ п╡ п©п╣я─я┬я┐ п╡п╨п╩п╟пЄп╣пҐя┐. }
  Routines[Current].Position := Size;
  for I := 0 to CallFixCount - 1 do
    if CallFixRoutine[I] = Current then
      Patch(CallFixPosition[I], Size - (CallFixPosition[I] + 4));

  if AsmRoutine then
  begin
    { assembler; nostackframe: п╠п╣пЇ п©я─п╬п╩п╬пЁп╟ п╧ п╣п©я√п╩п╬пЁп╟, `ret` п©п╦я┬п╣ п╟п╡я┌п╬я─. }
    Statement(Body);
    AsmRoutine := False;
    Current := -1;
    LocalCount := 0;
    Exit;
  end;

  Emit($55);                             { push rbp }
  Emit3($48, $89, $E5);                  { mov rbp, rsp }
  Emit3($48, $81, $EC);                  { sub rsp, imm32 }
  EmitNumber(16 * ((8 * FrameSlots + 15) div 16), 4);
  EmitZeroSlots(plFrame, FrameSlots);
  if Routines[Current].Level > 0 then
  begin
    { r10 п©я─п╦п╧я┬п╬п╡ п╡я√пЄ п╡п╦п╨п╩п╦п╨п╟я┤п╟: я┌я─п╦п╪п╟я■п╪п╬ я─п╟п╪п╨я┐ п╠п╟я┌я▄п╨п╟ п╡ я│п╡п╬я■п╪я┐ я│п╩п╬я┌я√. }
    Emit3($4C, $89, $95);                { mov [rbp+d32], r10 }
    EmitNumber(LongWord(Routines[Current].StaticLinkSlot), 4);
  end;
  Statement(Body);
  EmitReturn;
  Current := -1;
  LocalCount := 0;
end;

{ PE32+ EFI-пЇп╟я│я┌п╬я│я┐пҐп╬п╨: п╬пЄп╦пҐ я─п╬пЇпЄя√п╩ .text, п╠п╣пЇ п©п╣я─п╣пҐп╣я│п╣пҐя▄ (п╨п╬пЄ пҐп╣ пЇп╟п╩п╣пІп╦я┌я▄
  п╡я√пЄ п╟пЄя─п╣я│п╦), п╡я┘я√пЄ - п©п╬я┤п╟я┌п╬п╨ п╨п╬пЄя┐. }
procedure WritePeHeader;
var
  CodeLength, Total, ImageSize: LongInt;
  I: LongInt;
begin
  while Size mod $200 <> 0 do
    Emit(0);
  Total := Size;
  CodeLength := Total - UefiHeaderSize;
  ImageSize := $1000 + ((CodeLength + $FFF) div $1000) * $1000;
  Size := 0;
  Emit(Ord('M')); Emit(Ord('Z'));
  while Size < $3C do
    Emit(0);
  EmitNumber($40, 4);                    { e_lfanew }
  EmitNumber($00004550, 4);              { PE\0\0 }
  EmitNumber($8664, 2);                  { x86-64 }
  EmitNumber(1, 2);                      { я─п╬пЇпЄя√п╩я√п╡ }
  EmitNumber(0, 8);
  EmitNumber(0, 4);
  EmitNumber(240, 2);                    { я─п╬пЇп╪я√я─ п╬п©я├я√п╧пҐп╬пЁп╬ пЇп╟пЁп╬п╩п╬п╡п╨п╟ }
  EmitNumber($0022, 2);                  { п╡п╦п╨п╬пҐя┐п╡п╟пҐп╦п╧, п╟пЄя─п╣я│п╦ п©п╬пҐп╟пЄ 2 п⌠я√п▒ }
  EmitNumber($20B, 2);                   { PE32+ }
  EmitNumber(0, 2);
  EmitNumber(CodeLength, 4);
  EmitNumber(0, 8);
  EmitNumber($1000, 4);                  { я┌п╬я┤п╨п╟ п╡я┘п╬пЄя┐ }
  EmitNumber($1000, 4);                  { п©п╬я┤п╟я┌п╬п╨ п╨п╬пЄя┐ }
  EmitNumber($140000000, 8);             { п╠п╟пІп╟пҐп╟ п╟пЄя─п╣я│п╟ }
  EmitNumber($1000, 4);                  { п╡п╦я─я√п╡пҐя▌п╡п╟пҐпҐя▐ я─п╬пЇпЄя√п╩я√п╡ }
  EmitNumber($200, 4);                   { п╡п╦я─я√п╡пҐя▌п╡п╟пҐпҐя▐ я┐ я└п╟п╧п╩я√ }
  EmitNumber(0, 8);
  EmitNumber(0, 4);                      { п╡п╣я─я│я√я≈ п·п║, п╬п╠я─п╟пЇя┐, п©я√пЄя│п╦я│я┌п╣п╪п╦ }
  EmitNumber(0, 4);
  EmitNumber(ImageSize, 4);
  EmitNumber(UefiHeaderSize, 4);
  EmitNumber(0, 4);                      { п╨п╬пҐя┌я─п╬п╩я▄пҐп╟ я│я┐п╪п╟ }
  EmitNumber(10, 2);                     { EFI-пЇп╟я│я┌п╬я│я┐пҐп╬п╨ }
  EmitNumber(0, 2);
  EmitNumber($100000, 8);                { я│я┌п╣п╨ }
  EmitNumber($1000, 8);
  EmitNumber(0, 8);                      { п╨я┐п©п╟ }
  EmitNumber(0, 8);
  EmitNumber(0, 4);
  EmitNumber(16, 4);                     { п╨п╟я┌п╟п╩п╬пЁя√п╡ пЄп╟пҐп╦я┘ }
  for I := 1 to 16 do
    EmitNumber(0, 8);
  Emit(Ord('.')); Emit(Ord('t')); Emit(Ord('e')); Emit(Ord('x')); Emit(Ord('t'));
  EmitNumber(0, 2);
  Emit(0);
  EmitNumber(CodeLength, 4);             { п╡я√я─я┌я┐п╟п╩я▄пҐп╦п╧ я─п╬пЇп╪я√я─ }
  EmitNumber($1000, 4);                  { п╟пЄя─п╣я│п╟ я─п╬пЇпЄя√п╩я┐ }
  EmitNumber(CodeLength, 4);             { я─п╬пЇп╪я√я─ я┐ я└п╟п╧п╩я√ }
  EmitNumber(UefiHeaderSize, 4);         { пЇя│я┐п╡ я┐ я└п╟п╧п╩я√ }
  EmitNumber(0, 8);
  EmitNumber(0, 4);
  EmitNumber($60000020, 4);              { п╨п╬пЄ, п╡п╦п╨п╬пҐя┐п╡п╟пҐп╦п╧, я┤п╦я┌п╟пҐп╦п╧ }
  while Size < UefiHeaderSize do
    Emit(0);
  Size := Total;
end;

procedure WriteHeader;
var
  Total, Bss, BssStart: LongInt;
begin
  if Target = ctUefi then
  begin
    WritePeHeader;
    Exit;
  end;
  Total := Size;
  { .bss: пЁп╩п╬п╠п╟п╩я▄пҐя√ пЇп╪я√пҐпҐя√ пЇп╟ п╨я√пҐя├п╣п╪ п╬п╠я─п╟пЇя┐, пЇ п╡п╦я─я√п╡пҐя▌п╡п╟пҐпҐя▐п╪ пҐп╟ я│я┌п╬я─я√пҐп╨я┐.
    пё я└п╟п╧п╩я√ я≈я┘ пҐп╣п╪п╟я■ - п╬п╨я─п╣п╪п╦п╧ я│п╣пЁп╪п╣пҐя┌ п╪п╟я■ p_filesz = 0, п╟ p_memsz = Bss;
    я▐пЄя─п╬ п╡я√пЄпЄп╟я■ я├я√ я│я┌п╬я─я√пҐп╨п╦ пҐя┐п╩я▐п╪п╦. }
  Bss := 8 * GlobalSlots;
  BssStart := (Total + $FFF) and not $FFF;
  Size := 0;
  Emit($7F); Emit(Ord('E')); Emit(Ord('L')); Emit(Ord('F'));
  Emit3(2, 1, 1);                { 64 п╠я√я┌п╦, little-endian, п╡п╣я─я│я√я▐ 1 }
  EmitNumber(0, 8);
  Emit(0);
  EmitNumber(2, 2);              { п╡п╦п╨п╬пҐя┐п╡п╟пҐп╦п╧ }
  EmitNumber(62, 2);             { x86-64 }
  EmitNumber(1, 4);
  EmitNumber(LoadAddress + HeaderSize, 8);
  EmitNumber(64, 8);             { я┌п╟п╠п╩п╦я├я▐ я│п╣пЁп╪п╣пҐя┌я√п╡ }
  EmitNumber(0, 8);
  EmitNumber(0, 4);
  EmitNumber(64, 2);
  EmitNumber(56, 2);
  EmitNumber(2, 2);              { пЄп╡п╟ п╬п©п╦я│п╦ я│п╣пЁп╪п╣пҐя┌я√п╡ }
  EmitNumber(0, 6);
  { п║п╣пЁп╪п╣пҐя┌ 0: п╬п╠я─п╟пЇ - пЇп╟пЁп╬п╩п╬п╡п╬п╨ я√ п╨п╬пЄ. п⌡п╦я┬п╣ я┤п╦я┌п╟я┌п╦ п╧ п╡п╦п╨п╬пҐя┐п╡п╟я┌п╦. }
  EmitNumber(1, 4);              { PT_LOAD }
  EmitNumber(5, 4);              { PF_R | PF_X }
  EmitNumber(0, 8);
  EmitNumber(LoadAddress, 8);
  EmitNumber(LoadAddress, 8);
  EmitNumber(QWord(Total), 8);
  EmitNumber(QWord(Total), 8);
  EmitNumber($1000, 8);
  { п║п╣пЁп╪п╣пҐя┌ 1: .bss - пЁп╩п╬п╠п╟п╩я▄пҐя√ пЇп╪я√пҐпҐя√. п⌡п╦я┬п╣ я┤п╦я┌п╟я┌п╦ п╧ п©п╦я│п╟я┌п╦, я┐ я└п╟п╧п╩я√
    пҐя┐п╩я▄ п╠п╟п╧я┌я√п╡, я┐ п©п╟п╪'я▐я┌я√ - Bss. п╒п╟п╨ п╨п╬пЄ пҐп╣ я│я┌п╟я■ пЇп╟п©п╦я│я┐п╡п╟пҐп╦п╪ (W^X). }
  EmitNumber(1, 4);              { PT_LOAD }
  EmitNumber(6, 4);              { PF_R | PF_W }
  EmitNumber(QWord(BssStart), 8);
  EmitNumber(QWord(LoadAddress + BssStart), 8);
  EmitNumber(QWord(LoadAddress + BssStart), 8);
  EmitNumber(0, 8);              { p_filesz: я┐ я└п╟п╧п╩я√ .bss пҐп╣п╪п╟я■ }
  EmitNumber(QWord(Bss), 8);
  EmitNumber($1000, 8);
  Size := Total;
  { п░пЄя─п╣я│п╟ п╨я√пҐя├я▐ .bss я┐ mov r15, imm64 - я┌п╣п©п╣я─, п╨п╬п╩п╦ я─п╬пЇп╪я√я─ п╬п╠я─п╟пЇя┐ п╡я√пЄп╬п╪п╦п╧. }
  if GlobalBaseFix >= 0 then
    Patch64(GlobalBaseFix, QWord(LoadAddress + BssStart + QWord(Bss)));
end;

function NextUsedUnit(Source: PChar; SourceLength: LongInt;
  var Cursor: LongInt; out NameOffset, NameLength: LongInt;
  out Qualified: Boolean): Boolean;
var
  Lexer: TLexer;
  Token: TToken;
  InUses, Expect: Boolean;
begin
  NextUsedUnit := False;
  Qualified := False;
  NameOffset := 0;
  NameLength := 0;
  LexerInit(Lexer, Source, SourceLength);
  InUses := False;
  Expect := False;
  repeat
    Token := LexerNext(Lexer);
    if Token.Offset < Cursor then
    begin
      { пёпІп╣ п╡я√пЄпЄп╟пҐя√ я√п╪п╣пҐп╟: п╩п╦я┬п╣ я│я┌п╣пІп╦п╪п╬ пЇп╟ я│я┌п╟пҐп╬п╪ я─п╣я┤п╣пҐпҐя▐. }
      if Token.Kind = tkUses then
      begin
        InUses := True;
        Expect := True;
      end
      else if InUses and (Token.Kind = tkSemicolon) then
        InUses := False
      else if InUses and (Token.Kind = tkComma) then
        Expect := True;
      Continue;
    end;
    if Token.Kind = tkUses then
    begin
      InUses := True;
      Expect := True;
    end
    else if InUses and (Token.Kind = tkSemicolon) then
      InUses := False
    else if InUses and (Token.Kind = tkComma) then
      Expect := True
    else if InUses and Expect and (Token.Kind = tkIdentifier) then
    begin
      NameOffset := Token.Offset;
      NameLength := Token.Length;
      Expect := False;
      { п║п╨п╩п╟пЄп╣пҐя√ я√п╪п╣пҐп╟ п╪п╬пЄя┐п╩я√п╡ я┐ uses пҐп╣ п╡я┘п╬пЄя▐я┌я▄ пЄп╬ п©п╬я┌п╬я┤пҐп╬пЁп╬
        п╨п╬пҐя┌я─п╟п╨я┌я┐ п я√я│я┌п╬я┤п╨п╦. п≈я┤п╦я┌я┐я■п╪п╬ п╡я│п╣ я√п╪'я▐, п╟п╩п╣ п©п╬пЇпҐп╟я┤п╟я■п╪п╬ п╧п╬пЁп╬
        я▐п╨ пҐп╣п©я─п╦п©я┐я│я┌п╦п╪п╣, я┴п╬п╠ пЇп╟п╡п╟пҐя┌п╟пІя┐п╡п╟я┤ п╡я√пЄп╪п╬п╡п╦п╡ пЄп╬ п©п╬я┬я┐п╨я┐ я└п╟п╧п╩п╟. }
      repeat
        Token := LexerNext(Lexer);
        if Token.Kind <> tkDot then
          Break;
        Qualified := True;
        Token := LexerNext(Lexer);
        if Token.Kind <> tkIdentifier then
          Break;
        NameLength := Token.Offset + Token.Length - NameOffset;
      until False;
      Cursor := NameOffset + NameLength;
      Exit(True);
    end
    else if InUses and Expect then
    begin
      { п╘п╬я│я▄ я√пҐя┬п╣ пЇп╟п╪я√я│я┌я▄ я√п╪п╣пҐя√. }
      Qualified := True;
      NameOffset := Token.Offset;
      NameLength := Token.Length;
      Cursor := Token.Offset + Token.Length;
      Exit(True);
    end;
  until (Token.Kind = tkEof) or (Token.Kind = tkInvalid);
end;

{ пїп╦ п╡пІп╣ п╬п╠я─п╬п╠п╩п╣пҐп╬ п╪п╬пЄя┐п╩я▄ я√пЇ я┌п╟п╨п╦п╪ я√п╪'я▐п╪. }
function ModuleSeen(const Modules: TModuleList; Upto: LongInt; Offset,
  Length: LongInt): Boolean;
var
  I, NameOff, NameLen: LongInt;
  Lexer: TLexer;
  Token: TToken;
begin
  ModuleSeen := False;
  for I := 0 to Upto - 1 do
    if Modules[I].Arena^.Nodes[Modules[I].Root].Kind = akUnit then
    begin
      { п├п╪'я▐ п╪п╬пЄя┐п╩я▐ - п©п╣я─я┬п╦п╧ я√пЄп╣пҐя┌п╦я└я√п╨п╟я┌п╬я─ п©я√я│п╩я▐ unit. }
      LexerInit(Lexer, Modules[I].Source, Modules[I].SourceLength);
      Token := LexerNext(Lexer);
      Token := LexerNext(Lexer);
      NameOff := Token.Offset;
      NameLen := Token.Length;
      { п я─п╟п©п╨п╬п╡п╣ я√п╪'я▐ unit: wsm.memmap. }
      repeat
        Token := LexerNext(Lexer);
        if Token.Kind <> tkDot then
          Break;
        Token := LexerNext(Lexer);
        if Token.Kind <> tkIdentifier then
          Break;
        NameLen := Token.Offset + Token.Length - NameOff;
      until False;
      if SameName(PtrInt(Modules[I].Source) + NameOff, NameLen, Offset,
        Length) then
        Exit(True);
    end;
end;

function HasBody(Routine: TAstNodeId): Boolean;
var
  Child: TAstNodeId;
begin
  HasBody := False;
  Child := Tree^.Nodes[Routine].FirstChild;
  while Child >= 0 do
  begin
    if (Tree^.Nodes[Child].Kind = akCompoundStatement) or
       (Tree^.Nodes[Child].Kind = akAssemblerStatement) then
      Exit(True);
    Child := Tree^.Nodes[Child].NextSibling;
  end;
end;

procedure CompileModule(var Modules: TModuleList; Index, Count: LongInt;
  out Body: TAstNodeId);
var
  Root, Child: TAstNodeId;
  Cursor, NameOffset, NameLength, Unused: LongInt;
  Qualified, IsProgram: Boolean;
begin
  Body := -1;
  Unused := 0;
  CompilingModule := Index;
  ModuleRoutineStart := RoutineCount;
  NestingLevel := 0;
  { п▓п╦пЄп╦п╪я√ п╪п╬пЄя┐п╩я√: я│п╟п╪ я√ п╡я│я√, я┴п╬ п╡пІп╣ я│п╨п╬п╪п©я√п╩я▄п╬п╡п╟пҐя√ (uses я√пЄп╣ п©п╣я─я┬п╦п╪). }
  { @Modules - п╟пЄя─п╣я│п╟ я│п╩п╬я┌п╟ п©п╟я─п╟п╪п╣я┌я─п╟-п©п╬я│п╦п╩п╟пҐпҐя▐, п╟ пҐп╣ п╪п╟я│п╦п╡я┐: п╠п╣я─п╣п╪п╬
    п╟пЄя─п╣я│я┐ п©п╣я─я┬п╬пЁп╬ п╣п╩п╣п╪п╣пҐя┌п╟ п╧ п©я─п╦п╡п╬пЄп╦п╪п╬ пЄп╬ п©п╬п╨п╟пІя┤п╦п╨п╟ пҐп╟ п╡п╣я│я▄ п╪п╟я│п╦п╡. }
  ModulesNow := PModuleList(@Modules[0]);
  ModulesVisible := Index + 1;
  Text := Modules[Index].Source;
  TextLength := Modules[Index].SourceLength;
  Tree := Modules[Index].Arena;
  Root := Modules[Index].Root;
  ProgramName := -1;
  IsProgram := Index = Count - 1;
  if (Root < 0) or (Tree^.Nodes[Root].Kind <> akProgram) and
     (Tree^.Nodes[Root].Kind <> akUnit) or
     (IsProgram <> (Tree^.Nodes[Root].Kind = akProgram)) then
  begin
    Fail(ceNotProgram, Root);
    Exit;
  end;
  { пёя│я√ п╪п╬пЄя┐п╩я√ пЇ uses п╪п╟я▌я┌я▄ п╠я┐я┌п╦ п╡пІп╣ п╬п╠я─п╬п╠п╩п╣пҐя√ (пЇп╟п╩п╣пІпҐп╬я│я┌я√ п╧пЄя┐я┌я▄ п©п╣я─я┬п╦п╪п╦). }
  Cursor := 0;
  while NextUsedUnit(Text, TextLength, Cursor, NameOffset, NameLength,
    Qualified) do
    { п║п╨п╩п╟пЄп╣пҐя√ я√п╪п╣пҐп╟ п╪п╬пЄя┐п╩я√п╡ (wsm.memmap) - пЇп╡п╦я┤п╟п╧пҐя√ п╪п╬пЄя┐п╩я√ я▐пЄя─п╟, пҐп╣ п╡я√пЄп╪п╬п╡п╟. }
    if not ModuleSeen(Modules, Index, NameOffset, NameLength) then
    begin
      FailureOffset := NameOffset;
      Failure := ceUnknownName;
      Exit;
    end;
  { п÷я─п╬я┘я√пЄ 1: я┌п╦п©п╦, п╨п╬пҐя│я┌п╟пҐя┌п╦ п╧ пЇп╟пЁп╬п╩п╬п╡п╨п╦ п©я√пЄп©я─п╬пЁя─п╟п╪. п▒п╣пЇ пҐя▄п╬пЁп╬ п╡п╦п╨п╩п╦п╨
    п©я√пЄп©я─п╬пЁя─п╟п╪п╦, п╬пЁп╬п╩п╬я┬п╣пҐп╬я≈ пҐп╦пІя┤п╣, пҐп╣ п╪п╟п╡ п╠п╦ п╟пЄя─п╣я│п╦ п╡ я┌п╟п╠п╩п╦я├я√ Routines. }
  Child := Tree^.Nodes[Root].FirstChild;
  while (Child >= 0) and (Failure = ceNone) do
  begin
    case Tree^.Nodes[Child].Kind of
      akIdentifier: if IsProgram and (ProgramName < 0) then ProgramName := Child;
      akConstSection: DeclareConstants(Child);
      akTypeSection: DeclareTypes(Child);
      akRoutineDeclaration:
        { п≈п╟пЁп╬п╩п╬п╡п╬п╨ п╡ interface п╠п╣пЇ я┌я√п╩п╟ - п╩п╦я┬п╣ п╬п╠я√я├я▐пҐп╨п╟. }
        if HasBody(Child) or
           ((Tree^.Nodes[Child].Value and KISTOCHKA_ROUTINE_FORWARD) <> 0) or
           not IsProgram then
        begin
          Unused := 0;
          Current := DeclareRoutineHeader(Child, Unused);
          Current := -1;
        end
        else if IsProgram then
          Fail(ceUnsupported, Child);
      akVarSection, akCompoundStatement: ;   { я≈я┘ п╠п╣я─п╣ п©я─п╬я┘я√пЄ 2 }
    else
      Fail(ceUnsupported, Child);
    end;
    Child := Tree^.Nodes[Child].NextSibling;
  end;

  { п÷я─п╬я┘я√пЄ 2: пЇп╪я√пҐпҐя√, я┌я√п╩п╟ п╧ пЁп╬п╩п╬п╡пҐп╟ п©я─п╬пЁя─п╟п╪п╟. akVarSection пҐп╟п╡п╪п╦я│пҐп╬ я┌я┐я┌:
    пЁп╩п╬п╠п╟п╩я▄пҐп╟ пЇп╪я√пҐпҐп╟, п╬пЁп╬п╩п╬я┬п╣пҐп╟ пҐп╦пІя┤п╣, пҐп╣ п╪п╟я■ я│я┌п╟я┌п╦ п╡п╦пЄп╦п╪п╬я▌ я┌я√п╩я┐ п╡п╦я┴п╣
    (refuse_later_global). }
  Unused := 0;
  Child := Tree^.Nodes[Root].FirstChild;
  while (Child >= 0) and (Failure = ceNone) do
  begin
    case Tree^.Nodes[Child].Kind of
      akVarSection: DeclareVariables(Child, Unused);
      akIdentifier, akConstSection, akTypeSection: ;   { я┐пІп╣ п╡ п©я─п╬я┘п╬пЄя√ 1 }
      akRoutineDeclaration:
        if HasBody(Child) then
          CompileRoutine(Child)
        else if (Tree^.Nodes[Child].Value and KISTOCHKA_ROUTINE_FORWARD) = 0 then
        begin
          if IsProgram then
            Fail(ceUnsupported, Child);
        end;
      akCompoundStatement:
        if IsProgram then
          Body := Child
        else
          Fail(ceUnsupported, Child);
    else
      Fail(ceUnsupported, Child);
    end;
    Child := Tree^.Nodes[Child].NextSibling;
  end;
end;

function GenerateElfModules(var Modules: TModuleList; Count: LongInt;
  var Image: TImage; out ImageLength: LongInt; out Error: TCodeError;
  out ErrorOffset, ErrorModule: LongInt): Boolean;
var
  Body, Main: TAstNodeId;
  M, ToMain: LongInt;
begin
  Buffer := @Image;
  if Target = ctUefi then
    HeaderSize := UefiHeaderSize
  else
    HeaderSize := LinuxHeaderSize;
  Size := HeaderSize;
  Failure := ceNone;
  FailureOffset := 0;
  CompilingModule := 0;
  GlobalCount := 0;
  GlobalSlots := 0;
  ArgvSlot := 0;
  if Target = ctLinux then
  begin
    Inc(GlobalSlots);
    ArgvSlot := -8 * GlobalSlots;
  end;
  GlobalBaseFix := -1;
  RoutineCount := 0;
  SigCount := 0;
  ViaActive := False;
  LocalCount := 0;
  NestingLevel := 0;
  LoopCount := 0;
  LoopNest := 0;
  BreakCount := 0;
  FieldCount := 0;
  UserTypeCount := 0;
  AsmRoutine := False;
  PoolLength := 0;
  LastStoreEnd := -1;
  PoolFixCount := 0;
  InitCount := 0;
  CallFixCount := 0;
  FillChar(IsOpenArrayDesc, SizeOf(IsOpenArrayDesc), 0);
  InitDescs;
  Current := -1;
  ResultSlot := 0;
  ProgramName := -1;
  Body := -1;
  Main := -1;
  ErrorModule := 0;
  Text := nil;
  TextLength := 0;
  Tree := nil;

  { п╒п╬я┤п╨п╟ п╡я┘п╬пЄя┐ - п©п╣я─п╣я┘я√пЄ я┤п╣я─п╣пЇ п©я√пЄп©я─п╬пЁя─п╟п╪п╦ пЄп╬ пЁп╬п╩п╬п╡пҐп╬я≈ п©я─п╬пЁя─п╟п╪п╦. }
  ToMain := Jump($E9, 0);

  if (Count < 1) or (Count > KISTOCHKA_MAX_MODULES) then
    Failure := ceNotProgram;
  M := 0;
  while (M < Count) and (Failure = ceNone) do
  begin
    ErrorModule := M;
    CompileModule(Modules, M, Count, Body);
    if M = Count - 1 then
      Main := Body;
    Inc(M);
  end;

  if (Failure = ceNone) and (Main < 0) then
    Fail(ceUnsupported, Modules[Count - 1].Root);

  if Failure = ceNone then
  begin
    Land(ToMain);
    if Target = ctUefi then
    begin
      { п≈п╠п╦я─п╟я■п╪п╬ я─п╣пЁя√я│я┌я─п╦, я▐п╨я√ пЇп╟ ABI п╪я┐я│я▐я┌я▄ п©п╣я─п╣пІп╦я┌п╦ п╡п╦п╨п╩п╦п╨: rdi, rsi, r15. }
      Emit2($57, $56);           { push rdi; push rsi }
      Emit2($41, $57);           { push r15 }
    end;
    if Target = ctUefi then
    begin
      Emit3($49, $89, $E7);      { mov r15, rsp }
      Emit3($48, $81, $EC);      { sub rsp, imm32 }
      EmitNumber(16 * ((8 * GlobalSlots + 15) div 16), 4);
      EmitZeroSlots(plGlobal, GlobalSlots);
    end
    else
    begin
      { Linux: пЁп╩п╬п╠п╟п╩я▄пҐя√ пЇп╪я√пҐпҐя√ пІп╦п╡я┐я┌я▄ я┐ .bss пЇп╟ п╨я√пҐя├п╣п╪ п╬п╠я─п╟пЇя┐. r15
        я┐п╨п╟пЇя┐я■ пҐп╟ п╨я√пҐп╣я├я▄ .bss, я┌п╬пІ пЇя│я┐п╡п╦ п╩п╦я┬п╟я▌я┌я▄я│я▐ п╡я√пЄ'я■п╪пҐп╦п╪п╦, я▐п╨ я√ п╡
        я─п╟п╪я├я√. п║п╟п╪я┐ п╟пЄя─п╣я│я┐ пЇпҐп╟я■п╪п╬ п╩п╦я┬п╣ п©я√я│п╩я▐ я┌п╬пЁп╬, я▐п╨ я│п╨п╩п╟пЄп╣пҐп╬ п╡п╣я│я▄ п╨п╬пЄ,
        я┌п╬п╪я┐ я┌я┐я┌ п╩п╦я┬п╟я■я┌я▄я│я▐ п©п╬п╩п╣ п©я√пЄ пҐп╣я≈ (GlobalBaseFix). п²я┐п╩п╦я┌п╦ .bss пҐп╣
        я┌я─п╣п╠п╟: я▐пЄя─п╬ п╡я√пЄпЄп╟я■ я├я√ я│я┌п╬я─я√пҐп╨п╦ пҐя┐п╩я▐п╪п╦. }
      Emit2($49, $BF);           { mov r15, imm64 }
      GlobalBaseFix := Size;
      EmitNumber(0, 8);
      Emit3($49, $89, $A7);      { mov [r15+ArgvSlot], rsp }
      EmitNumber(LongWord(ArgvSlot), 4);
    end;
    for M := 0 to InitCount - 1 do
      JumpBack($E8, 0, InitThunk[M]);    { call я√пҐя√я├я√п╟п╩я√пЇп╟я┌п╬я─п╟ }
    Statement(Main);
    Emit2($31, $C0);
    EmitExit;
    FlushPool;
    { forward п╠п╣пЇ я┌я√п╩п╟: п╡п╦п╨п╩п╦п╨п╦ п╩п╦я┬п╦п╩п╦я│я▐ п╠ п╠п╣пЇ п╟пЄя─п╣я│п╦. }
    { п▓п╦п╨п╩п╦п╨ п╠п╣пЇ п╟пЄя─п╣я│п╦: forward п╟п╠п╬ пЇп╟пЁп╬п╩п╬п╡п╬п╨, я┤п╦я■ я┌я√п╩п╬ пҐп╣ пЇ'я▐п╡п╦п╩п╬я│я▄. }
    for M := 0 to CallFixCount - 1 do
      if Routines[CallFixRoutine[M]].Position < 0 then
        Failure := ceUnknownName;
  end;

  if Failure = ceNone then
    WriteHeader;

  Error := Failure;
  ErrorOffset := FailureOffset;
  if Failure = ceNone then
    ImageLength := Size
  else
    ImageLength := 0;
  GenerateElfModules := Failure = ceNone;
end;

procedure SetCodeTarget(Target: TCodeTarget);
begin
  kistochka_codegen.Target := Target;
end;

function GenerateElf(Source: PChar; SourceLength: LongInt;
  var Arena: TAstArena; Root: TAstNodeId; var Image: TImage;
  out ImageLength: LongInt; out Error: TCodeError;
  out ErrorOffset: LongInt): Boolean;
var
  Modules: TModuleList;
  Module: LongInt;
begin
  Modules[0].Source := Source;
  Modules[0].SourceLength := SourceLength;
  Modules[0].Arena := @Arena;
  Modules[0].Root := Root;
  GenerateElf := GenerateElfModules(Modules, 1, Image, ImageLength, Error,
    ErrorOffset, Module);
end;

end.
