{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{
  Самотест тверезост╕ ╕конок столу - pure FPC, без LCL.

  Нав╕що. Дан╕ ╕конок (ui/src/vy_icons_data.inc, ui/src/vy_icons_rhombic.pas)
  правляться руками й генератором (tools/pascal/wsm_gen_icons.pas), а ╕снуюч╕
  самотести перев╕ряють контракт малювання, а не сам╕ малюнки. Тому три тих╕
  дефекти даних доходили до екрана й були видн╕ лише оком:

  1. ПОРОЖНЯ. У малюнку нема╓ жодного '#': ус╕ п╕ксел╕ ' ' або '.'. На стол╕
     зам╕сть значка - р╕вне м╕сце, ╕ н╕що не пада╓.
  2. ЗАЛИТА. Ув╕мкнено все: ╕ кадр 32x32 ц╕лком, ╕ кожен п╕ксель маски. Так
     бува╓, коли маска випадково стала суц╕льною або малюнок залився '#' -
     найчаст╕ше в╕д збитого генератора чи обр╕заного рядка в .inc.
  3. ОДНАКОВА. Два р╕зн╕ ╕ндекси мають поб╕тово однакову б╕тмаску: один
     малюнок загубився, ╕ його м╕сце зайняла коп╕я сус╕да.

  Що саме перев╕ря╓ться - намальований кадр, а не сир╕ рядки: ╕конка йде через
  справжн╕й шлях малювання (DrawIcon для вбудованих, DrawMaskedIcon для
  ромб╕чних), ╕ п╕ксел╕ рахуються з TFrame. Так тест ловить ╕ з╕псован╕ дан╕,
  ╕ з╕псовану маску.

  Пор╕г насиченост╕ N = 20 ув╕мкнених п╕ксел╕в усередин╕ ромб╕чно╖ маски.
  Ромб╕чна маска 32x32 закрива╓ 480 п╕ксел╕в, тож 20 - це близько 4 % площ╕
  силуету: будь-який справжн╕й штрих значка да╓ значно б╕льше, а порожн╕й
  малюнок - р╕вно 0. Пор╕г навмисно низький, щоб не залежати в╕д поточного
  малюнка: у наявних даних найб╕дн╕ша ╕конка (Вишня, плоский стиль) ма╓ 73
  п╕ксел╕ в масц╕, тобто запас ~3,6x. П╕дняти пор╕г означало б "заф╕ксувати"
  конкретний малюнок ╕ ламатися в╕д кожно╖ художньо╖ правки.

  Дан╕ ╕конок цей тест не править: якщо знайдено дефект, в╕н лише назива╓
  ╕ндекс, назву й число - р╕шення за автором даних.

  Запуск: vy_icons_sanity_selftest [--selftest] (аргументи ╕гноруються,
  --selftest прийма╓ться заради ╓диного циклу в ui-core.yml).
  Код виходу: 0 - усе гаразд, ╕накше - к╕льк╕сть збо╖в.
}

program vy_icons_sanity_selftest;

{$mode objfpc}{$H+}
{ Без директиви codepage utf8 навмисно: вона перекодову╓ л╕терали в кодову
  стор╕нку комп╕лятора, ╕ в CI-раннер╕ (локаль C) кирилиця в пов╕домленнях
  виходить знаками '?'. Решта самотест╕в у ui/tests так само без не╖, ╕ ╖хн╕й
  вив╕д чита╓ться. }

uses
  SysUtils, vy_frame, vy_icons, vy_icons_rhombic;

const
  { М╕н╕мум ув╕мкнених п╕ксел╕в усередин╕ ромб╕чно╖ маски; об╜рунтування - у шапц╕. }
  MinInkInMask = 20;

type
  { Рядки 32x32 як звичайн╕ string: open array у DrawMaskedIcon прийма╓ саме ╖х
    (string[32] ╕з TRhombicRows туди не передати). }
  TRowSet = array[0..IconSize - 1] of string;

var
  Failures: LongInt;
  Checks: LongInt;
  { Канон╕чна ромб╕чна маска: у вбудованих ╕конок власно╖ маски в даних нема╓,
    тому беремо геометр╕ю силуету з vy_icons_rhombic (обидв╕ ромб╕чн╕ ╕конки
    мають ту саму маску). }
  Diamond: TRowSet;

procedure Check(const Cond: Boolean; const What: string);
begin
  Inc(Checks);
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

procedure CopyRows(const Src: TRhombicRows; out Dst: TRowSet);
var
  R: LongInt;
begin
  for R := 0 to IconSize - 1 do
    Dst[R] := Src[R];
end;

{ Чи вв╕мкнено п╕ксель маски; рядок ╕ншо╖ довжини вважа╓мо прозорим, щоб
  обр╕заний рядок давав зб╕й у перев╕рц╕ форми, а не читання за межами. }
function MaskOn(const Mask: TRowSet; X, Y: LongInt): Boolean;
begin
  Result := (Length(Mask[Y]) = IconSize) and (Mask[Y][X + 1] = '#');
end;

{ Раху╓ в кадр╕: усього ув╕мкнених п╕ксел╕в (Total), п╕ксел╕в маски (MaskPixels)
  ╕ ув╕мкнених п╕ксел╕в усередин╕ маски (результат). }
function InkInMask(const F: TFrame; const Mask: TRowSet;
  out Total, MaskPixels: LongInt): LongInt;
var
  X, Y: LongInt;
begin
  Result := 0;
  Total := 0;
  MaskPixels := 0;
  for Y := 0 to IconSize - 1 do
    for X := 0 to IconSize - 1 do
    begin
      if MaskOn(Mask, X, Y) then
        Inc(MaskPixels);
      if FrameGet(F, X, Y) then
      begin
        Inc(Total);
        if MaskOn(Mask, X, Y) then
          Inc(Result);
      end;
    end;
end;

{ Б╕тмаска кадру, обр╕зана маскою: 1024 символи '0'/'1' у порядку рядк╕в. }
function Signature(const F: TFrame; const Mask: TRowSet): string;
var
  X, Y: LongInt;
  S: string;
begin
  SetLength(S, IconSize * IconSize);
  for Y := 0 to IconSize - 1 do
    for X := 0 to IconSize - 1 do
      if FrameGet(F, X, Y) and MaskOn(Mask, X, Y) then
        S[Y * IconSize + X + 1] := '1'
      else
        S[Y * IconSize + X + 1] := '0';
  Result := S;
end;

function StyleLabel(Style: LongInt): string;
begin
  if Style = 0 then
    Result := #$D0#$CC#$CF#$D3#$CB#$C9#$CA' '#$D3#$D4#$C9#$CC#$D8
  else
    Result := #$DA#$CD#$A6#$DB#$C1#$CE#$C9#$CA' '#$D3#$D4#$C9#$CC#$D8;
end;

{ Вбудован╕ ╕конки (vy_icons): 7 значк╕в, обидва стил╕ малюнка. }
procedure TestBuiltIn;
var
  Style, I, J, Total, MaskPixels, Inside, FramePixels: LongInt;
  F: TFrame;
  Sigs: array[0..IconStyleCount - 1, 0..IconCount - 1] of string;
  Where: string;
begin
  FramePixels := IconSize * IconSize;

  Check(MaskOn(Diamond, IconSize div 2, IconSize div 2),
    #$CB#$C1#$CE#$CF#$CE#$A6#$DE#$CE#$C1' '#$D2#$CF#$CD#$C2#$A6#$DE#$CE#$C1' '#$CD#$C1#$D3#$CB#$C1' '#$DA#$C1#$D0#$CF#$D7#$CE#$C5#$CE#$C1' '#$D7' '#$C3#$C5#$CE#$D4#$D2#$A6);
  Check(not MaskOn(Diamond, 0, 0),
    #$CB#$C1#$CE#$CF#$CE#$A6#$DE#$CE#$C1' '#$D2#$CF#$CD#$C2#$A6#$DE#$CE#$C1' '#$CD#$C1#$D3#$CB#$C1' '#$D0#$D2#$CF#$DA#$CF#$D2#$C1' '#$D7' '#$CC#$A6#$D7#$CF#$CD#$D5' '#$D7#$C5#$D2#$C8#$CE#$D8#$CF#$CD#$D5' '#$CB#$D5#$D4#$A6);

  for Style := 0 to IconStyleCount - 1 do
  begin
    Check(IconStyleApply(Style), #$D3#$D4#$C9#$CC#$D8' ' + IntToStr(Style) + ' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1);

    for I := 0 to IconCount - 1 do
    begin
      Where := #$A6#$CB#$CF#$CE#$CB#$C1' ' + IntToStr(I) + ' '#$22 + IconName(I) + #$22' (' +
        StyleLabel(Style) + ')';

      FrameInit(F, IconSize, IconSize);
      DrawIcon(F, 0, 0, I, False);
      Inside := InkInMask(F, Diamond, Total, MaskPixels);

      { Не порожня. }
      Check(Inside >= MinInkInMask,
        Where + ': '#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$2D' ' + IntToStr(Inside) + ' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7' '#$D5' '#$CD#$C1#$D3#$C3#$A6', '#$D4#$D2#$C5#$C2#$C1' >= ' +
        IntToStr(MinInkInMask));

      { Не суц╕льна: н╕ весь кадр, н╕ весь силует маски. }
      Check(Total < FramePixels,
        Where + ': '#$DA#$C1#$CC#$C9#$D4#$C1' '#$2D' '#$D5#$D3#$A6' ' + IntToStr(FramePixels) + ' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7' '#$CB#$C1#$C4#$D2#$D5' '#$D5#$D7#$A6#$CD#$CB#$CE#$C5#$CE#$CF);
      Check(Inside < MaskPixels,
        Where + ': '#$DA#$C1#$CC#$C9#$D4#$C1' '#$D7' '#$CD#$C5#$D6#$C1#$C8' '#$CD#$C1#$D3#$CB#$C9' '#$2D' '#$D5#$D3#$A6' ' + IntToStr(MaskPixels) +
        ' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7' '#$D3#$C9#$CC#$D5#$C5#$D4#$D5' '#$D5#$D7#$A6#$CD#$CB#$CE#$C5#$CE#$CF);

      Sigs[Style, I] := Signature(F, Diamond);
    end;

    { Не однакова: жодн╕ дв╕ р╕зн╕ ╕конки не мають т╕╓╖ само╖ б╕тмаски.
      Пор╕вню╓мо в межах одного стилю: р╕зн╕ стил╕ - це р╕зн╕ шари даних,
      ╕ для частини ╕конок вони навмисно зб╕гаються. }
    for I := 0 to IconCount - 1 do
      for J := I + 1 to IconCount - 1 do
        Check(Sigs[Style, I] <> Sigs[Style, J],
          #$A6#$CB#$CF#$CE#$CB#$C9' ' + IntToStr(I) + ' '#$22 + IconName(I) + #$22' '#$D4#$C1' ' + IntToStr(J) +
          ' '#$22 + IconName(J) + #$22' '#$CD#$C1#$C0#$D4#$D8' '#$CF#$C4#$CE#$C1#$CB#$CF#$D7#$D5' '#$C2#$A6#$D4#$CD#$C1#$D3#$CB#$D5' (' + StyleLabel(Style) + ')');
  end;

  Check(IconStyleApply(0), #$D3#$D4#$C9#$CC#$D8' '#$D0#$CF#$D7#$C5#$D2#$CE#$C5#$CE#$CF' '#$C4#$CF' '#$D0#$CC#$CF#$D3#$CB#$CF#$C7#$CF);
end;

{ Ромб╕чн╕ ╕конки (vy_icons_rhombic): малюнок плюс власна маска силуету. }
procedure TestRhombic;
var
  I, J, Total, MaskPixels, Inside, FramePixels: LongInt;
  F: TFrame;
  Art, Msk: TRowSet;
  Sigs: array[0..RhombicIconCount - 1] of string;
  Where: string;
begin
  FramePixels := RhombicIconSize * RhombicIconSize;

  for I := 0 to RhombicIconCount - 1 do
  begin
    Where := #$D2#$CF#$CD#$C2#$A6#$DE#$CE#$C1' '#$A6#$CB#$CF#$CE#$CB#$C1' ' + IntToStr(I) + ' '#$22 + RhombicIcons[I].Name + #$22;

    CopyRows(RhombicIcons[I].Art, Art);
    CopyRows(RhombicIcons[I].Mask, Msk);

    { Форма даних: кожен рядок р╕вно 32 символи. Обр╕заний рядок з╕псу╓ й
      маску, тому пов╕домля╓мо про нього окремо. }
    for J := 0 to IconSize - 1 do
    begin
      Check(Length(Art[J]) = IconSize,
        Where + ': '#$D2#$D1#$C4#$CF#$CB' '#$CD#$C1#$CC#$C0#$CE#$CB#$C1' ' + IntToStr(J) + ' '#$CD#$C1#$A4' ' + IntToStr(Length(Art[J])) +
        ' '#$D3#$C9#$CD#$D7#$CF#$CC#$A6#$D7' '#$DA#$C1#$CD#$A6#$D3#$D4#$D8' ' + IntToStr(IconSize));
      Check(Length(Msk[J]) = IconSize,
        Where + ': '#$D2#$D1#$C4#$CF#$CB' '#$CD#$C1#$D3#$CB#$C9' ' + IntToStr(J) + ' '#$CD#$C1#$A4' ' + IntToStr(Length(Msk[J])) +
        ' '#$D3#$C9#$CD#$D7#$CF#$CC#$A6#$D7' '#$DA#$C1#$CD#$A6#$D3#$D4#$D8' ' + IntToStr(IconSize));
    end;

    FrameInit(F, IconSize, IconSize);
    DrawMaskedIcon(F, 0, 0, Art, Msk, False);
    Inside := InkInMask(F, Msk, Total, MaskPixels);

    Check(MaskPixels > 0, Where + ': '#$CD#$C1#$D3#$CB#$C1' '#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$2D' '#$CE#$C5#$CD#$C1#$A4' '#$D6#$CF#$C4#$CE#$CF#$C7#$CF' '#$D0#$A6#$CB#$D3#$C5#$CC#$D1' '#$D3#$C9#$CC#$D5#$C5#$D4#$D5);
    Check(Inside >= MinInkInMask,
      Where + ': '#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$2D' ' + IntToStr(Inside) + ' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7' '#$D5' '#$CD#$C1#$D3#$C3#$A6', '#$D4#$D2#$C5#$C2#$C1' >= ' +
      IntToStr(MinInkInMask));
    Check(Total < FramePixels,
      Where + ': '#$DA#$C1#$CC#$C9#$D4#$C1' '#$2D' '#$D5#$D3#$A6' ' + IntToStr(FramePixels) + ' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7' '#$CB#$C1#$C4#$D2#$D5' '#$D5#$D7#$A6#$CD#$CB#$CE#$C5#$CE#$CF);
    if MaskPixels > 0 then
      Check(Inside < MaskPixels,
        Where + ': '#$DA#$C1#$CC#$C9#$D4#$C1' '#$D7' '#$CD#$C5#$D6#$C1#$C8' '#$CD#$C1#$D3#$CB#$C9' '#$2D' '#$D5#$D3#$A6' ' + IntToStr(MaskPixels) +
        ' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6#$D7' '#$D3#$C9#$CC#$D5#$C5#$D4#$D5' '#$D5#$D7#$A6#$CD#$CB#$CE#$C5#$CE#$CF);

    Sigs[I] := Signature(F, Msk);
  end;

  for I := 0 to RhombicIconCount - 1 do
    for J := I + 1 to RhombicIconCount - 1 do
      Check(Sigs[I] <> Sigs[J],
        #$D2#$CF#$CD#$C2#$A6#$DE#$CE#$A6' '#$A6#$CB#$CF#$CE#$CB#$C9' ' + IntToStr(I) + ' '#$22 + RhombicIcons[I].Name + #$22' '#$D4#$C1' ' +
        IntToStr(J) + ' '#$22 + RhombicIcons[J].Name + #$22' '#$CD#$C1#$C0#$D4#$D8' '#$CF#$C4#$CE#$C1#$CB#$CF#$D7#$D5' '#$C2#$A6#$D4#$CD#$C1#$D3#$CB#$D5);
end;

begin
  Failures := 0;
  Checks := 0;

  Check(IconCount > 0, #$CB#$C1#$D4#$C1#$CC#$CF#$C7' '#$D7#$C2#$D5#$C4#$CF#$D7#$C1#$CE#$C9#$C8' '#$A6#$CB#$CF#$CE#$CF#$CB' '#$CE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA);
  Check(RhombicIconCount > 0, #$CB#$C1#$D4#$C1#$CC#$CF#$C7' '#$D2#$CF#$CD#$C2#$A6#$DE#$CE#$C9#$C8' '#$A6#$CB#$CF#$CE#$CF#$CB' '#$CE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA);
  CopyRows(RhombicIcons[0].Mask, Diamond);

  TestBuiltIn;
  TestRhombic;

  WriteLn('vy_icons_sanity selftest: ', Checks, ' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB', ', Failures, ' '#$DA#$C2#$CF#$A7#$D7);
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF': '#$D6#$CF#$C4#$CE#$C1' '#$A6#$CB#$CF#$CE#$CB#$C1' '#$CE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$D1', '#$CE#$C5' '#$DA#$C1#$CC#$C9#$D4#$C1' '#$A6' '#$CE#$C5' '#$C4#$D5#$C2#$CC#$C0#$A4' '#$A6#$CE#$DB#$D5)
  else
    WriteLn(#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF' '#$C4#$C5#$C6#$C5#$CB#$D4#$C9' '#$C4#$C1#$CE#$C9#$C8' '#$A6#$CB#$CF#$CE#$CF#$CB' '#$2D' '#$C4#$C1#$CE#$A6' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C5#$CE#$CF', '#$C4#$C9#$D7'. '#$D0#$CF#$D7#$A6#$C4#$CF#$CD#$CC#$C5#$CE#$CE#$D1' '#$D7#$C9#$DD#$C5);
  Halt(Failures);
end.
