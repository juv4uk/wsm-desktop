{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Самотест тверезості іконок столу - pure FPC, без LCL.

  Навіщо. Дані іконок (ui/src/vy_icons_data.inc, ui/src/vy_icons_rhombic.pas)
  правляться руками й генератором (tools/pascal/wsm_gen_icons.pas), а існуючі
  самотести перевіряють контракт малювання, а не самі малюнки. Тому три тихі
  дефекти даних доходили до екрана й були видні лише оком:

  1. ПОРОЖНЯ. У малюнку немає жодного '#': усі пікселі ' ' або '.'. На столі
     замість значка - рівне місце, і ніщо не падає.
  2. ЗАЛИТА. Увімкнено все: і кадр 32x32 цілком, і кожен піксель маски. Так
     буває, коли маска випадково стала суцільною або малюнок залився '#' -
     найчастіше від збитого генератора чи обрізаного рядка в .inc.
  3. ОДНАКОВА. Два різні індекси мають побітово однакову бітмаску: один
     малюнок загубився, і його місце зайняла копія сусіда.

  Що саме перевіряється - намальований кадр, а не сирі рядки: іконка йде через
  справжній шлях малювання (DrawIcon для вбудованих, DrawMaskedIcon для
  ромбічних), і пікселі рахуються з TFrame. Так тест ловить і зіпсовані дані,
  і зіпсовану маску.

  Поріг насиченості N = 20 увімкнених пікселів усередині ромбічної маски.
  Ромбічна маска 32x32 закриває 480 пікселів, тож 20 - це близько 4 % площі
  силуету: будь-який справжній штрих значка дає значно більше, а порожній
  малюнок - рівно 0. Поріг навмисно низький, щоб не залежати від поточного
  малюнка: у наявних даних найбідніша іконка (Вишня, плоский стиль) має 73
  пікселі в масці, тобто запас ~3,6x. Підняти поріг означало б "зафіксувати"
  конкретний малюнок і ламатися від кожної художньої правки.

  Дані іконок цей тест не править: якщо знайдено дефект, він лише називає
  індекс, назву й число - рішення за автором даних.

  Запуск: vy_icons_sanity_selftest [--selftest] (аргументи ігноруються,
  --selftest приймається заради єдиного циклу в ui-core.yml).
  Код виходу: 0 - усе гаразд, інакше - кількість збоїв.
}

program vy_icons_sanity_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}
{ Без директиви codepage utf8 навмисно: вона перекодовує літерали в кодову
  сторінку компілятора, і в CI-раннері (локаль C) кирилиця в повідомленнях
  виходить знаками '?'. Решта самотестів у ui/tests так само без неї, і їхній
  вивід читається. }

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_frame, vy_icons, vy_icons_rhombic;

const
  { Мінімум увімкнених пікселів усередині ромбічної маски; обґрунтування - у шапці. }
  MinInkInMask = 20;

type
  { Рядки 32x32 як звичайні string: open array у DrawMaskedIcon приймає саме їх
    (string[32] із TRhombicRows туди не передати). }
  TRowSet = array[0..IconSize - 1] of string;

var
  Failures: LongInt;
  Checks: LongInt;
  { Канонічна ромбічна маска: у вбудованих іконок власної маски в даних немає,
    тому беремо геометрію силуету з vy_icons_rhombic (обидві ромбічні іконки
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

{ Чи ввімкнено піксель маски; рядок іншої довжини вважаємо прозорим, щоб
  обрізаний рядок давав збій у перевірці форми, а не читання за межами. }
function MaskOn(const Mask: TRowSet; X, Y: LongInt): Boolean;
begin
  Result := (Length(Mask[Y]) = IconSize) and (Mask[Y][X + 1] = '#');
end;

{ Рахує в кадрі: усього увімкнених пікселів (Total), пікселів маски (MaskPixels)
  і увімкнених пікселів усередині маски (результат). }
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

{ Бітмаска кадру, обрізана маскою: 1024 символи '0'/'1' у порядку рядків. }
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
    Result := 'змішаний стиль';
end;

{ Вбудовані іконки (vy_icons): 7 значків, обидва стилі малюнка. }
procedure TestBuiltIn;
var
  Style, I, J, Total, MaskPixels, Inside, FramePixels: LongInt;
  F: TFrame;
  Sigs: array[0..IconStyleCount - 1, 0..IconCount - 1] of string;
  Where: string;
begin
  FramePixels := IconSize * IconSize;

  Check(MaskOn(Diamond, IconSize div 2, IconSize div 2),
    'канонічна ромбічна маска заповнена в центрі');
  Check(not MaskOn(Diamond, 0, 0),
    'канонічна ромбічна маска прозора в лівому верхньому куті');

  for Style := 0 to IconStyleCount - 1 do
  begin
    Check(IconStyleApply(Style), 'стиль ' + IntToStr(Style) + ' приймається');

    for I := 0 to IconCount - 1 do
    begin
      Where := 'іконка ' + IntToStr(I) + ' "' + IconName(I) + '" (' +
        StyleLabel(Style) + ')';

      FrameInit(F, IconSize, IconSize);
      DrawIcon(F, 0, 0, I, False);
      Inside := InkInMask(F, Diamond, Total, MaskPixels);

      { Не порожня. }
      Check(Inside >= MinInkInMask,
        Where + ': порожня - ' + IntToStr(Inside) + ' пікселів у масці, треба >= ' +
        IntToStr(MinInkInMask));

      { Не суцільна: ні весь кадр, ні весь силует маски. }
      Check(Total < FramePixels,
        Where + ': залита - усі ' + IntToStr(FramePixels) + ' пікселів кадру увімкнено');
      Check(Inside < MaskPixels,
        Where + ': залита в межах маски - усі ' + IntToStr(MaskPixels) +
        ' пікселів силуету увімкнено');

      Sigs[Style, I] := Signature(F, Diamond);
    end;

    { Не однакова: жодні дві різні іконки не мають тієї самої бітмаски.
      Порівнюємо в межах одного стилю: різні стилі - це різні шари даних,
      і для частини іконок вони навмисно збігаються. }
    for I := 0 to IconCount - 1 do
      for J := I + 1 to IconCount - 1 do
        Check(Sigs[Style, I] <> Sigs[Style, J],
          'іконки ' + IntToStr(I) + ' "' + IconName(I) + '" та ' + IntToStr(J) +
          ' "' + IconName(J) + '" мають однакову бітмаску (' + StyleLabel(Style) + ')');
  end;

  Check(IconStyleApply(0), 'стиль повернено до плоского');
end;

{ Ромбічні іконки (vy_icons_rhombic): малюнок плюс власна маска силуету. }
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
    Where := 'ромбічна іконка ' + IntToStr(I) + ' "' + RhombicIcons[I].Name + '"';

    CopyRows(RhombicIcons[I].Art, Art);
    CopyRows(RhombicIcons[I].Mask, Msk);

    { Форма даних: кожен рядок рівно 32 символи. Обрізаний рядок зіпсує й
      маску, тому повідомляємо про нього окремо. }
    for J := 0 to IconSize - 1 do
    begin
      Check(Length(Art[J]) = IconSize,
        Where + ': рядок малюнка ' + IntToStr(J) + ' має ' + IntToStr(Length(Art[J])) +
        ' символів замість ' + IntToStr(IconSize));
      Check(Length(Msk[J]) = IconSize,
        Where + ': рядок маски ' + IntToStr(J) + ' має ' + IntToStr(Length(Msk[J])) +
        ' символів замість ' + IntToStr(IconSize));
    end;

    FrameInit(F, IconSize, IconSize);
    DrawMaskedIcon(F, 0, 0, Art, Msk, False);
    Inside := InkInMask(F, Msk, Total, MaskPixels);

    Check(MaskPixels > 0, Where + ': маска порожня - немає жодного пікселя силуету');
    Check(Inside >= MinInkInMask,
      Where + ': порожня - ' + IntToStr(Inside) + ' пікселів у масці, треба >= ' +
      IntToStr(MinInkInMask));
    Check(Total < FramePixels,
      Where + ': залита - усі ' + IntToStr(FramePixels) + ' пікселів кадру увімкнено');
    if MaskPixels > 0 then
      Check(Inside < MaskPixels,
        Where + ': залита в межах маски - усі ' + IntToStr(MaskPixels) +
        ' пікселів силуету увімкнено');

    Sigs[I] := Signature(F, Msk);
  end;

  for I := 0 to RhombicIconCount - 1 do
    for J := I + 1 to RhombicIconCount - 1 do
      Check(Sigs[I] <> Sigs[J],
        'ромбічні іконки ' + IntToStr(I) + ' "' + RhombicIcons[I].Name + '" та ' +
        IntToStr(J) + ' "' + RhombicIcons[J].Name + '" мають однакову бітмаску');
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Failures := 0;
  Checks := 0;

  Check(IconCount > 0, 'каталог вбудованих іконок не порожній');
  Check(RhombicIconCount > 0, 'каталог ромбічних іконок не порожній');
  CopyRows(RhombicIcons[0].Mask, Diamond);

  TestBuiltIn;
  TestRhombic;

  WriteLn('vy_icons_sanity selftest: ', Checks, ' перевірок, ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено: жодна іконка не порожня, не залита і не дублює іншу')
  else
    WriteLn('знайдено дефекти даних іконок - дані не змінено, див. повідомлення вище');
  Halt(Failures);
end.
