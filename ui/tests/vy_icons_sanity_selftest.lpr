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

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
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
    Result := 'плоский стиль'
  else
    Result := 'зм╕шаний стиль';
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
    'канон╕чна ромб╕чна маска заповнена в центр╕');
  Check(not MaskOn(Diamond, 0, 0),
    'канон╕чна ромб╕чна маска прозора в л╕вому верхньому кут╕');

  for Style := 0 to IconStyleCount - 1 do
  begin
    Check(IconStyleApply(Style), 'стиль ' + IntToStr(Style) + ' прийма╓ться');

    for I := 0 to IconCount - 1 do
    begin
      Where := '╕конка ' + IntToStr(I) + ' "' + IconName(I) + '" (' +
        StyleLabel(Style) + ')';

      FrameInit(F, IconSize, IconSize);
      DrawIcon(F, 0, 0, I, False);
      Inside := InkInMask(F, Diamond, Total, MaskPixels);

      { Не порожня. }
      Check(Inside >= MinInkInMask,
        Where + ': порожня - ' + IntToStr(Inside) + ' п╕ксел╕в у масц╕, треба >= ' +
        IntToStr(MinInkInMask));

      { Не суц╕льна: н╕ весь кадр, н╕ весь силует маски. }
      Check(Total < FramePixels,
        Where + ': залита - ус╕ ' + IntToStr(FramePixels) + ' п╕ксел╕в кадру ув╕мкнено');
      Check(Inside < MaskPixels,
        Where + ': залита в межах маски - ус╕ ' + IntToStr(MaskPixels) +
        ' п╕ксел╕в силуету ув╕мкнено');

      Sigs[Style, I] := Signature(F, Diamond);
    end;

    { Не однакова: жодн╕ дв╕ р╕зн╕ ╕конки не мають т╕╓╖ само╖ б╕тмаски.
      Пор╕вню╓мо в межах одного стилю: р╕зн╕ стил╕ - це р╕зн╕ шари даних,
      ╕ для частини ╕конок вони навмисно зб╕гаються. }
    for I := 0 to IconCount - 1 do
      for J := I + 1 to IconCount - 1 do
        Check(Sigs[Style, I] <> Sigs[Style, J],
          '╕конки ' + IntToStr(I) + ' "' + IconName(I) + '" та ' + IntToStr(J) +
          ' "' + IconName(J) + '" мають однакову б╕тмаску (' + StyleLabel(Style) + ')');
  end;

  Check(IconStyleApply(0), 'стиль повернено до плоского');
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
    Where := 'ромб╕чна ╕конка ' + IntToStr(I) + ' "' + RhombicIcons[I].Name + '"';

    CopyRows(RhombicIcons[I].Art, Art);
    CopyRows(RhombicIcons[I].Mask, Msk);

    { Форма даних: кожен рядок р╕вно 32 символи. Обр╕заний рядок з╕псу╓ й
      маску, тому пов╕домля╓мо про нього окремо. }
    for J := 0 to IconSize - 1 do
    begin
      Check(Length(Art[J]) = IconSize,
        Where + ': рядок малюнка ' + IntToStr(J) + ' ма╓ ' + IntToStr(Length(Art[J])) +
        ' символ╕в зам╕сть ' + IntToStr(IconSize));
      Check(Length(Msk[J]) = IconSize,
        Where + ': рядок маски ' + IntToStr(J) + ' ма╓ ' + IntToStr(Length(Msk[J])) +
        ' символ╕в зам╕сть ' + IntToStr(IconSize));
    end;

    FrameInit(F, IconSize, IconSize);
    DrawMaskedIcon(F, 0, 0, Art, Msk, False);
    Inside := InkInMask(F, Msk, Total, MaskPixels);

    Check(MaskPixels > 0, Where + ': маска порожня - нема╓ жодного п╕кселя силуету');
    Check(Inside >= MinInkInMask,
      Where + ': порожня - ' + IntToStr(Inside) + ' п╕ксел╕в у масц╕, треба >= ' +
      IntToStr(MinInkInMask));
    Check(Total < FramePixels,
      Where + ': залита - ус╕ ' + IntToStr(FramePixels) + ' п╕ксел╕в кадру ув╕мкнено');
    if MaskPixels > 0 then
      Check(Inside < MaskPixels,
        Where + ': залита в межах маски - ус╕ ' + IntToStr(MaskPixels) +
        ' п╕ксел╕в силуету ув╕мкнено');

    Sigs[I] := Signature(F, Msk);
  end;

  for I := 0 to RhombicIconCount - 1 do
    for J := I + 1 to RhombicIconCount - 1 do
      Check(Sigs[I] <> Sigs[J],
        'ромб╕чн╕ ╕конки ' + IntToStr(I) + ' "' + RhombicIcons[I].Name + '" та ' +
        IntToStr(J) + ' "' + RhombicIcons[J].Name + '" мають однакову б╕тмаску');
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Failures := 0;
  Checks := 0;

  Check(IconCount > 0, 'каталог вбудованих ╕конок не порожн╕й');
  Check(RhombicIconCount > 0, 'каталог ромб╕чних ╕конок не порожн╕й');
  CopyRows(RhombicIcons[0].Mask, Diamond);

  TestBuiltIn;
  TestRhombic;

  WriteLn('vy_icons_sanity selftest: ', Checks, ' перев╕рок, ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено: жодна ╕конка не порожня, не залита ╕ не дублю╓ ╕ншу')
  else
    WriteLn('знайдено дефекти даних ╕конок - дан╕ не зм╕нено, див. пов╕домлення вище');
  Halt(Failures);
end.
