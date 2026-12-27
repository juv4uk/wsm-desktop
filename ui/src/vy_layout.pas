{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Розкладки клавіатури. Клавіша в системі це фізична клавіша (її ідентифікатор збігається з
  літерою US-розкладки: a..z, 0..9, розділові знаки kMinus..kSlash), а розкладка лише
  переводить її в текст UTF-8. Тому сполучення (Ctrl+S, Alt+F4) працюють за фізичною клавішею
  в будь-якій розкладці, а друкований текст залежить від поточної розкладки.

  Розкладки: 0 США (ENG), 1 українська стандартна ЙЦУКЕН (УКР). Перемикає Alt+Shift
  (рішення власника 2026-12-14): подія kLayout. Шрифт "Вишнева" має лише літери української
  абетки, тому апостроф стоїть на клавіші з тильдою як звичайний ', а N не підтримано (Shift+3 дає #).
}
unit vy_layout;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

const
  LayoutCount = 2;
  LayoutUs = 0;
  LayoutUk = 1;

var
  LayoutCur: LongInt = 0;   { поточна розкладка сеансу }

function LayoutName(Layout: LongInt): string;     { 'ENG', 'УКР' }
procedure LayoutToggle;                           { наступна розкладка по колу }
{ Текст (UTF-8), який друкує клавіша Key з модифікаторами Mods у розкладці Layout;
  '' якщо клавіша нічого не друкує (або тримають Ctrl чи Alt). }
function KeyText(Layout, Key, Mods: LongInt): string;
{ Байт, яким цей один символ видно в сітці fp (кирилиця це слоти драйвера, ASCII лишається);
  0, якщо символа там немає. Саме байт, а не кодова точка: клітинка терміналу байтова,
  а таблиця слотів vyshnia_drv описана байтами KOI8-U. }
function FpByteOfText(const S: string): LongInt;

implementation

uses
  vy_events, vy_text;

const
  UkLower: array[0..25] of string = ('ф', 'и', 'с', 'в', 'у', 'а', 'п', 'р', 'ш', 'о', 'л', 'д', 'ь',
    'т', 'щ', 'з', 'й', 'к', 'і', 'е', 'г', 'м', 'ц', 'ч', 'н', 'я');
  UkUpper: array[0..25] of string = ('Ф', 'И', 'С', 'В', 'У', 'А', 'П', 'Р', 'Ш', 'О', 'Л', 'Д', 'Ь',
    'Т', 'Щ', 'З', 'Й', 'К', 'І', 'Е', 'Г', 'М', 'Ц', 'Ч', 'Н', 'Я');
  { розділові клавіші в порядку kMinus..kSlash: - = [ ] ; ' ` \ , . / }
  UkPunctPlain: array[0..10] of string = ('-', '=', 'х', 'ї', 'ж', 'є', '''', 'ґ', 'б', 'ю', '.');
  UkPunctShift: array[0..10] of string = ('_', '+', 'Х', 'Ї', 'Ж', 'Є', '~', 'Ґ', 'Б', 'Ю', ',');
  UsPunctPlain = '-=[];''`\,./';
  UsPunctShift = '_+{}:"~|<>?';
  DigitShiftUs = ')!@#$%^&*(';
  DigitShiftUk = ')!"#;%:?*(';
  { абетка fp: слоти драйвера vyshnia_drv (див. ui/fp/gen_uk.py) }
  FpUpper = 'АБВГҐДЕЄЖЗИІЇЙКЛМНОПРСТУФХЦЧШЩЬЮЯ';
  FpLower = 'абвгґдеєжзиіїйклмнопрстуфхцчшщьюя';

function LayoutName(Layout: LongInt): string;
begin
  { Індекс поза межами не має називатися реальною розкладкою: раніше
    будь-яке значення, крім LayoutUk, повертало 'ENG', тобто -1 і 99
    мовчки виглядали як американська розкладка. Знайдено
    vy_layout_selftest, який доти не запускався в CI. }
  case Layout of
    LayoutUs: LayoutName := 'ENG';
    LayoutUk: LayoutName := 'УКР';
  else
    LayoutName := '?';
  end;
end;

procedure LayoutToggle;
begin
  LayoutCur := (LayoutCur + 1) mod LayoutCount;
end;

function KeyText(Layout, Key, Mods: LongInt): string;
var
  Sh: Boolean;
begin
  KeyText := '';
  if (Mods and (modCtrl or modAlt or modSuper)) <> 0 then
    Exit;
  { Невідома розкладка не має друкувати літери: без цієї перевірки
    будь-який індекс, крім LayoutUk, мовчки працював як US - та сама
    вада, що була в LayoutName. }
  if (Layout <> LayoutUs) and (Layout <> LayoutUk) then
    Exit;
  Sh := (Mods and modShift) <> 0;
  if Key = kSpace then
    Exit(' ');
  if (Key >= Ord('a')) and (Key <= Ord('z')) then
  begin
    if Layout = LayoutUk then
    begin
      if Sh then KeyText := UkUpper[Key - Ord('a')] else KeyText := UkLower[Key - Ord('a')];
    end
    else if Sh then
      KeyText := Chr(Key - 32)
    else
      KeyText := Chr(Key);
  end
  else if (Key >= Ord('0')) and (Key <= Ord('9')) then
  begin
    if not Sh then
      KeyText := Chr(Key)
    else if Layout = LayoutUk then
      KeyText := DigitShiftUk[Key - Ord('0') + 1]
    else
      KeyText := DigitShiftUs[Key - Ord('0') + 1];
  end
  else if (Key >= kMinus) and (Key <= kSlash) then
  begin
    if Layout = LayoutUk then
    begin
      if Sh then KeyText := UkPunctShift[Key - kMinus] else KeyText := UkPunctPlain[Key - kMinus];
    end
    else if Sh then
      KeyText := UsPunctShift[Key - kMinus + 1]
    else
      KeyText := UsPunctPlain[Key - kMinus + 1];
  end;
end;

function FpByteOfText(const S: string): LongInt;
var
  P, N, Idx: LongInt;
  Cp: LongInt;
  A: string;
begin
  FpByteOfText := 0;
  { Текст тепер UTF-8: літера - це одна кодова точка на два-три байти. Беремо
    рівно одну кодову точку з S і шукаємо її НОМЕР серед кодових точок
    FpUpper + FpLower. Байтовий Length(S) = 1 і байтовий Pos(S, A) тут не
    годяться: кирилична літера в UTF-8 - це 2 байти, тож перше завжди давало
    0, а друге давало б байтовий зсув замість номера літери. }
  if Length(S) = 0 then
    Exit;                         { порожній рядок - не символ }
  P := 1;
  Cp := NextCodePoint(S, P);
  if P <= Length(S) then
    Exit;                         { більше ніж один символ }
  if Cp < $80 then
    Exit(Cp);                     { ASCII: байт і кодова точка збігаються }
  { слоти: 0x80..0xAF, 0xE0..0xEF, 0xF4..0xF7 для великих, потім малих літер }
  A := FpUpper + FpLower;
  Idx := -1;
  N := 0;
  P := 1;
  while P <= Length(A) do
  begin
    if NextCodePoint(A, P) = Cp then
    begin
      Idx := N;
      Break;
    end;
    Inc(N);
  end;
  if Idx < 0 then
    Exit;                         { літери немає в таблиці слотів }
  if Idx < 48 then
    FpByteOfText := $80 + Idx
  else if Idx < 64 then
    FpByteOfText := $E0 + Idx - 48
  else
    FpByteOfText := $F4 + Idx - 64;
end;

end.
