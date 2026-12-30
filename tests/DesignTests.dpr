{ What the IDE makes of the package. It is given the .dpk. }
program DesignTests;

{$APPTYPE CONSOLE}

uses
  SysUtils, Vcl.Forms, Ide.Components, Ide.Icons, Ide.Packages, ArtiOpenCV.Components, OpenCVReg;

var
  Failed: Boolean;
  List: TPackageList;
  Item: TPackage;
  I: Integer;

procedure Check(const Name: string; Good: Boolean);
begin
  if Good then
    WriteLn('ok   ', Name)
  else
    WriteLn('FAIL ', Name);
  Failed := Failed or not Good;
end;

begin
  Application.Initialize;
  List := TPackageList.Create;
  Item := List.Add(ParamStr(1));
  Check('no error ' + Item.Error, Item.Error = '');
  Check('nothing missing ' + Item.Missing.CommaText, Item.Missing.Count = 0);
  Check('unit with Register', SameText(Item.RegisterUnits.CommaText, 'OpenCVReg'));
  for I := 0 to Item.Icons.Count - 1 do
    LoadIcons(Item.Icons[I]);
  List.Free;
  RegisterUnit('OpenCVReg', Register);
  Check('registered ' + RegisterErrors, RegisterErrors = '');
  Check('unit of TCvFilter', UnitOfClass(TCvFilter) = 'ArtiOpenCV.Components');
  Check('picture of TCvFilter', FindIcon('TCvFilter') <> nil);
  Check('picture of TCvQRDetector', FindIcon('TCvQRDetector') <> nil);
  if Failed then
    Halt(1);
end.
