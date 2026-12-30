{ The library with OpenCV 5.1, and the C interface to it that native/artiocv.h describes. arti and Arti Studio put the
  library into a program that uses this unit. It is opened when it is first needed, so a program without it starts, and
  only the filters and the detection do not work. Programs use ArtiOpenCV.Images or ArtiOpenCV.Components. }
unit ArtiOpenCV.Lib;

{$mode delphi}{$H+}

interface

uses
  SysUtils;

type
  { Something is wrong with what was asked for, or with the library }
  EOpenCV = class(Exception);

const
  { The environment variable that names another directory with the library }
  OpenCVVariable = 'ARTI_OPENCV';

  ARTIOCV_FORMAT_GRAY = 1;
  ARTIOCV_FORMAT_BGR = 3;
  ARTIOCV_FORMAT_BGRA = 4;
  ARTIOCV_FORMAT_BGRX = 5;

var
  artiocv_interface: function: Integer; cdecl;
  artiocv_opencv_version: function: PAnsiChar; cdecl;
  artiocv_build_information: function: PAnsiChar; cdecl;
  artiocv_last_error: function: PAnsiChar; cdecl;

  artiocv_image_load: function(Pixels: PByte; Width, Height: Integer; Stride: Int64; Format: Integer): Pointer; cdecl;
  artiocv_image_copy: function(Image: Pointer): Pointer; cdecl;
  artiocv_image_free: procedure(Image: Pointer); cdecl;
  artiocv_image_width: function(Image: Pointer): Integer; cdecl;
  artiocv_image_height: function(Image: Pointer): Integer; cdecl;
  artiocv_image_is_gray: function(Image: Pointer): Integer; cdecl;
  artiocv_image_has_alpha: function(Image: Pointer): Integer; cdecl;
  artiocv_image_store: function(Image: Pointer; Pixels: PByte; Stride: Int64; Format: Integer): Integer; cdecl;

  artiocv_gray: function(Image: Pointer): Integer; cdecl;
  artiocv_invert: function(Image: Pointer): Integer; cdecl;
  artiocv_adjust: function(Image: Pointer; Brightness, Contrast, Saturation: Double): Integer; cdecl;
  artiocv_blur: function(Image: Pointer; Kind, Radius: Integer): Integer; cdecl;
  artiocv_sharpen: function(Image: Pointer; Radius: Integer; Amount: Double): Integer; cdecl;
  artiocv_edges: function(Image: Pointer; Low, High: Double): Integer; cdecl;
  artiocv_threshold: function(Image: Pointer; Level: Double; Used: PDouble): Integer; cdecl;
  artiocv_adaptive_threshold: function(Image: Pointer; Radius: Integer; Offset: Double): Integer; cdecl;
  artiocv_morph: function(Image: Pointer; Kind, Radius: Integer): Integer; cdecl;
  artiocv_equalize: function(Image: Pointer; Limit: Double): Integer; cdecl;
  artiocv_resize: function(Image: Pointer; Width, Height: Integer): Integer; cdecl;
  artiocv_turn: function(Image: Pointer; Kind: Integer): Integer; cdecl;
  artiocv_crop: function(Image: Pointer; X, Y, Width, Height: Integer): Integer; cdecl;

  artiocv_qr_find: function(Image: Pointer): Pointer; cdecl;
  artiocv_codes_free: procedure(Codes: Pointer); cdecl;
  artiocv_codes_count: function(Codes: Pointer): Integer; cdecl;
  artiocv_codes_corners: function(Codes: Pointer; Index: Integer; Corners: PSingle): Integer; cdecl;
  artiocv_codes_text: function(Codes: Pointer; Index: Integer; out Size, Utf8: Integer): PAnsiChar; cdecl;

{ Opens the library, or raises EOpenCV with what to do. }
procedure NeedOpenCV;
{ Whether the library can be used, and otherwise why not }
function HasOpenCV(out Problem: string): Boolean;
{ Such as 5.1.0 }
function OpenCVVersion: string;
{ How it was built, in many lines }
function OpenCVBuildInformation: string;

implementation

uses
  Math, SyncObjs, DynLibs;

const
  { ARTIOCV_INTERFACE in artiocv.h }
  NeededInterface = 1;
  {$if defined(DARWIN)}
  LibraryName = 'libartiopencv.dylib';
  {$elseif defined(MSWINDOWS)}
  LibraryName = 'artiopencv.dll';
  {$else}
  LibraryName = 'libartiopencv.so';
  {$endif}

var
  Lock: TCriticalSection;
  { It stays open until the program ends, because its threads may still be there. }
  Loaded: Boolean = False;

{ The library in the bundle of a Mac, or next to the program }
function FindLibrary: string;
begin
  Result := GetEnvironmentVariable(OpenCVVariable);
  if Result <> '' then Exit(IncludeTrailingPathDelimiter(Result) + LibraryName);
  Result := ExtractFilePath(ExpandFileName(ParamStr(0)));
  {$ifdef DARWIN}
  if FileExists(ExpandFileName(Result + '../Frameworks/' + LibraryName)) then
    Exit(ExpandFileName(Result + '../Frameworks/' + LibraryName));
  {$endif}
  Result := Result + LibraryName;
end;

procedure OpenLibrary;
var
  Handle: TLibHandle;
  FileName: string;
  Mask: TFPUExceptionMask;

  procedure Get(out Target; const Name: string);
  begin
    Pointer(Target) := GetProcAddress(Handle, Name);
    if Pointer(Target) = nil then
      raise EOpenCV.CreateFmt('%s has no %s.', [FileName, Name]);
  end;

begin
  FileName := FindLibrary;
  if not FileExists(FileName) then
    raise EOpenCV.CreateFmt('OpenCV is not there: %s. Arti Studio puts it next to the program when it builds it, ' +
      'and so does "arti bundle <program>".', [FileName]);
  { C divides by zero without an error, and Pascal does not. The functions of the library see to that themselves.
    What SetExceptionMask returns is not what was set before on a Mac with Apple Silicon. }
  Mask := GetExceptionMask;
  SetExceptionMask([exInvalidOp, exDenormalized, exZeroDivide, exOverflow, exUnderflow, exPrecision]);
  {$ifdef MSWINDOWS}
  Handle := LoadLibrary(UTF8Decode(FileName));
  {$else}
  Handle := LoadLibrary(FileName);
  {$endif}
  ClearExceptions(False);
  SetExceptionMask(Mask);
  if Handle = NilHandle then
    raise EOpenCV.CreateFmt('%s cannot be opened: %s', [FileName, GetLoadErrorStr]);
  try
    Get(artiocv_interface, 'artiocv_interface');
    if artiocv_interface() <> NeededInterface then
      raise EOpenCV.CreateFmt('%s has the interface %d, and %d is needed.', [FileName, artiocv_interface(),
        NeededInterface]);
    Get(artiocv_opencv_version, 'artiocv_opencv_version');
    Get(artiocv_build_information, 'artiocv_build_information');
    Get(artiocv_last_error, 'artiocv_last_error');
    Get(artiocv_image_load, 'artiocv_image_load');
    Get(artiocv_image_copy, 'artiocv_image_copy');
    Get(artiocv_image_free, 'artiocv_image_free');
    Get(artiocv_image_width, 'artiocv_image_width');
    Get(artiocv_image_height, 'artiocv_image_height');
    Get(artiocv_image_is_gray, 'artiocv_image_is_gray');
    Get(artiocv_image_has_alpha, 'artiocv_image_has_alpha');
    Get(artiocv_image_store, 'artiocv_image_store');
    Get(artiocv_gray, 'artiocv_gray');
    Get(artiocv_invert, 'artiocv_invert');
    Get(artiocv_adjust, 'artiocv_adjust');
    Get(artiocv_blur, 'artiocv_blur');
    Get(artiocv_sharpen, 'artiocv_sharpen');
    Get(artiocv_edges, 'artiocv_edges');
    Get(artiocv_threshold, 'artiocv_threshold');
    Get(artiocv_adaptive_threshold, 'artiocv_adaptive_threshold');
    Get(artiocv_morph, 'artiocv_morph');
    Get(artiocv_equalize, 'artiocv_equalize');
    Get(artiocv_resize, 'artiocv_resize');
    Get(artiocv_turn, 'artiocv_turn');
    Get(artiocv_crop, 'artiocv_crop');
    Get(artiocv_qr_find, 'artiocv_qr_find');
    Get(artiocv_codes_free, 'artiocv_codes_free');
    Get(artiocv_codes_count, 'artiocv_codes_count');
    Get(artiocv_codes_corners, 'artiocv_codes_corners');
    Get(artiocv_codes_text, 'artiocv_codes_text');
  except
    UnloadLibrary(Handle);
    raise;
  end;
end;

procedure NeedOpenCV;
begin
  if Loaded then Exit;
  Lock.Enter;
  try
    if not Loaded then
      OpenLibrary;
    Loaded := True;
  finally
    Lock.Leave;
  end;
end;

function HasOpenCV(out Problem: string): Boolean;
begin
  Problem := '';
  try
    NeedOpenCV;
  except
    on E: EOpenCV do
      Problem := E.Message;
  end;
  Result := Problem = '';
end;

function OpenCVVersion: string;
begin
  NeedOpenCV;
  Result := artiocv_opencv_version();
end;

function OpenCVBuildInformation: string;
begin
  NeedOpenCV;
  Result := artiocv_build_information();
end;

initialization
  Lock := TCriticalSection.Create;

finalization
  Lock.Free;

end.
