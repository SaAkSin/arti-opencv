program PackageTests;

{$APPTYPE CONSOLE}

uses
  TextTestRunner,
  ComponentsTest in 'Unit/ComponentsTest.pas';

begin
  TextTestRunner.RunRegisteredTests(rxbHaltOnFailures).Free;
end.
