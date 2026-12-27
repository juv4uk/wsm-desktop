{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Модуль, що вживає kmod_delete_global: його видно в замиканні програми,
  але сам його uses програма не бачить. }
unit kmod_delete_user;

{$mode fpc}{$CODEPAGE UTF8}{$H+}

interface

procedure TouchDelete;

implementation

uses
  kmod_delete_global;

procedure TouchDelete;
begin
  Delete := 7;
end;

end.
