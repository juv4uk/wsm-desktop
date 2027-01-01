{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Довжина ShortString через іменовану сталу: `string[NameMax]` і
  `string[NameMax + PrefixLen]`. FPC бере значення сталої, тож Кісточка
  мусить дати ті самі байти й той самий вивід. }
program kernel_shortstring_named_bound;

{$mode fpc}{$CODEPAGE UTF8}

const
  NameMax = 12;
  PrefixLen = 3;
  FullMax = NameMax + PrefixLen;

var
  Name: string[NameMax];
  Pre: string[PrefixLen];
  Full: string[FullMax];

begin
  Name := 'Bodha';
  Pre := 'web';
  Full := Pre + '-' + Name;
  WriteLn(Name, '|', Length(Name), '|', Length(Pre), '|', Length(Full));
  WriteLn(Full);
end.
