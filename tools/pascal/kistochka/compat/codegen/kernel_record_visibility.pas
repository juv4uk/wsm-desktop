{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_record_visibility;

{ Секції видимості в записі під {$modeswitch advancedrecords}. Це та форма,
  на якій стояв kernel/wsm_dma.pas: поля в private, решта в public. FPC
  дозволяє в записі лише private, public і strict перед ними (protected і
  published він відкидає сам); тут беремо private і public - саме те, що
  вжито в wsm_dma.pas, бо strict private FPC закриває навіть від коду того
  самого модуля. На макет запису ці маркери не впливають:
  поля лишаються в тій самій послідовності й з тими самими зсувами, тож
  Кісточка мусить їх пропустити, а не вважати іменами полів. }

{$mode fpc}{$modeswitch advancedrecords}{$CODEPAGE UTF8}{$H-}{$J-}

type
  TProof = record
  private
    FVirtualBase: LongInt;
    FByteLength: LongInt;
  public
    FTag: LongInt;
  end;

function Sum(const P: TProof): LongInt;
begin
  Sum := P.FVirtualBase + P.FByteLength + P.FTag;
end;

var
  P: TProof;
  Code: LongInt;
begin
  P.FVirtualBase := 1000;
  P.FByteLength := 20;
  P.FTag := 3;

  Code := Sum(P);          { 1023 }
  if Code = 1023 then
    Code := Code - 1000;   { 23 }

  Halt(Code);
end.
