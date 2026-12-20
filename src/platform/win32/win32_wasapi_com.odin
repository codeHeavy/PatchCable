package win32_platform

import win32 "core:sys/windows"

foreign import kernel32 "system:kernel32.lib"
foreign import ole32    "system:ole32.lib"
foreign import mmdevapi "system:mmdevapi.lib"
foreign import avrt     "system:avrt.lib"
foreign import combase  "system:runtimeobject.lib"

HSTRING :: distinct rawptr

@(default_calling_convention="system")
foreign kernel32 {
	QueryFullProcessImageNameW :: proc(hProcess: win32.HANDLE, dwFlags: win32.DWORD, lpExeName: [^]u16, lpdwSize: ^win32.DWORD) -> win32.BOOL ---
}

@(default_calling_convention="system")
foreign ole32 {
	CoInitializeEx      :: proc(pvReserved: rawptr, dwCoInit: win32.DWORD) -> win32.HRESULT ---
	CoUninitialize      :: proc() ---
	CoCreateInstance    :: proc(rclsid: ^win32.GUID, pUnkOuter: rawptr, dwClsContext: win32.DWORD, riid: ^win32.GUID, ppv: ^rawptr) -> win32.HRESULT ---
	CoTaskMemFree       :: proc(pv: rawptr) ---
	PropVariantClear    :: proc(pvar: ^PROPVARIANT) -> win32.HRESULT ---
}

@(default_calling_convention="system")
foreign mmdevapi {
	ActivateAudioInterfaceAsync :: proc(
		deviceInterfacePath: [^]u16,
		riid:                ^win32.GUID,
		activationParams:    ^PROPVARIANT,
		completionHandler:   ^IActivateAudioInterfaceCompletionHandler,
		activationOperation: ^^IActivateAudioInterfaceAsyncOperation,
	) -> win32.HRESULT ---
}

@(default_calling_convention="system")
foreign avrt {
	AvSetMmThreadCharacteristicsW :: proc(TaskName: [^]u16, TaskIndex: ^win32.DWORD) -> win32.HANDLE ---
	AvRevertMmThreadCharacteristics :: proc(AvrtHandle: win32.HANDLE) -> win32.BOOL ---
}

@(default_calling_convention="system")
foreign combase {
	RoGetActivationFactory :: proc(activatableClassId: HSTRING, iid: ^win32.GUID, factory: ^rawptr) -> win32.HRESULT ---
	WindowsCreateString    :: proc(sourceString: [^]u16, length: u32, str: ^HSTRING) -> win32.HRESULT ---
	WindowsDeleteString    :: proc(str: HSTRING) -> win32.HRESULT ---
}

COINIT_MULTITHREADED       :: win32.DWORD(0x0)
CLSCTX_ALL                 :: win32.DWORD(0x17)
DEVICE_STATE_ACTIVE        :: win32.DWORD(0x00000001)
STGM_READ                  :: win32.DWORD(0x00000000)

EDataFlow :: enum u32 {
	eRender  = 0,
	eCapture = 1,
	eAll     = 2,
}

ERole :: enum u32 {
	eConsole        = 0,
	eMultimedia     = 1,
	eCommunications = 2,
}

AUDCLNT_SHAREMODE :: enum u32 {
	SHARED    = 0,
	EXCLUSIVE = 1,
}

AUDCLNT_STREAMFLAGS_LOOPBACK             :: win32.DWORD(0x00020000)
AUDCLNT_STREAMFLAGS_EVENTCALLBACK        :: win32.DWORD(0x00040000)
AUDCLNT_STREAMFLAGS_AUTOCONVERTPCM       :: win32.DWORD(0x80000000)
AUDCLNT_STREAMFLAGS_SRC_DEFAULT_QUALITY  :: win32.DWORD(0x08000000)

AUDCLNT_BUFFERFLAGS_SILENT :: win32.DWORD(0x2)

WAVE_FORMAT_PCM        :: u16(0x0001)
WAVE_FORMAT_IEEE_FLOAT :: u16(0x0003)
WAVE_FORMAT_EXTENSIBLE :: u16(0xFFFE)

VT_LPWSTR :: u16(31)
VT_BLOB   :: u16(65)

CLSID_MMDeviceEnumerator := win32.GUID{0xBCDE0395, 0xE52F, 0x467C, {0x8E, 0x3D, 0xC4, 0x57, 0x92, 0x91, 0x69, 0x2E}}
IID_IMMDeviceEnumerator  := win32.GUID{0xA95664D2, 0x9614, 0x4F35, {0xA7, 0x46, 0xDE, 0x8D, 0xB6, 0x36, 0x17, 0xE6}}
IID_IAudioClient         := win32.GUID{0x1CB9AD4C, 0xDBFA, 0x4C32, {0xB1, 0x78, 0xC2, 0xF5, 0x68, 0xA7, 0x03, 0xB2}}
IID_IAudioCaptureClient  := win32.GUID{0xC8ADBD64, 0xE71E, 0x48A0, {0xA4, 0xDE, 0x18, 0x5C, 0x39, 0x5C, 0xD3, 0x17}}
IID_IAudioRenderClient   := win32.GUID{0xF294ACFC, 0x3146, 0x4483, {0xA7, 0xBF, 0xAD, 0xDC, 0xA7, 0xC2, 0x60, 0xE2}}
IID_IAudioSessionManager2 := win32.GUID{0x77AA99A0, 0x1BD6, 0x484F, {0x8B, 0xC7, 0x2C, 0x65, 0x4C, 0x9A, 0x9B, 0x6F}}
IID_IAudioSessionControl2 := win32.GUID{0xBFB7FF88, 0x7239, 0x4FC9, {0x8F, 0xA2, 0x07, 0xC9, 0x50, 0xBE, 0x9C, 0x6D}}
IID_IAudioMeterInformation := win32.GUID{0xC02216F6, 0x8C67, 0x4B5B, {0x9D, 0x00, 0xD0, 0x08, 0xE7, 0x3E, 0x00, 0x64}}
IID_IUnknown             := win32.GUID{0x00000000, 0x0000, 0x0000, {0xC0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x46}}
IID_IAgileObject         := win32.GUID{0x94EA2B94, 0xE9CC, 0x49E0, {0xC0, 0xFF, 0xEE, 0x64, 0xCA, 0x8F, 0x5B, 0x90}}
IID_IActivateAudioInterfaceCompletionHandler := win32.GUID{0x41D949AB, 0x9862, 0x444A, {0x80, 0xF6, 0xC2, 0x61, 0x33, 0x4D, 0xA5, 0xEB}}

KSDATAFORMAT_SUBTYPE_IEEE_FLOAT := win32.GUID{0x00000003, 0x0000, 0x0010, {0x80, 0x00, 0x00, 0xAA, 0x00, 0x38, 0x9B, 0x71}}
KSDATAFORMAT_SUBTYPE_PCM        := win32.GUID{0x00000001, 0x0000, 0x0010, {0x80, 0x00, 0x00, 0xAA, 0x00, 0x38, 0x9B, 0x71}}

IID_IAudioPolicyConfigFactory_Win11 := win32.GUID{0xAB3D4648, 0xE242, 0x459F, {0xB0, 0x2F, 0x54, 0x1C, 0x70, 0x30, 0x63, 0x24}}
IID_IAudioPolicyConfigFactory_Win10 := win32.GUID{0x2A59116D, 0x6C4F, 0x45E0, {0xA7, 0x4F, 0x70, 0x7E, 0x3F, 0xEF, 0x92, 0x58}}

PROPERTYKEY :: struct {
	fmtid: win32.GUID,
	pid:   win32.DWORD,
}

PKEY_Device_FriendlyName := PROPERTYKEY{
	fmtid = {0xA45C254E, 0xDF1C, 0x4EFD, {0x80, 0x20, 0x67, 0xD1, 0x46, 0xA8, 0x50, 0xE0}},
	pid   = 14,
}

BLOB :: struct {
	cbSize:    u32,
	pBlobData: [^]u8,
}

PROPVARIANT :: struct {
	vt:        u16,
	reserved1: u16,
	reserved2: u16,
	reserved3: u16,
	data:      struct #raw_union {
		pwszVal: win32.LPWSTR,
		blob:    BLOB,
		padding: [2]u64,
	},
}

WAVEFORMATEX :: struct #packed {
	wFormatTag:      u16,
	nChannels:       u16,
	nSamplesPerSec:  u32,
	nAvgBytesPerSec: u32,
	nBlockAlign:     u16,
	wBitsPerSample:  u16,
	cbSize:          u16,
}

WAVEFORMATEXTENSIBLE :: struct #packed {
	Format:        WAVEFORMATEX,
	wValidBitsPerSample: u16,
	dwChannelMask: u32,
	SubFormat:     win32.GUID,
}

AUDIOCLIENT_ACTIVATION_TYPE_PROCESS_LOOPBACK :: u32(1)
PROCESS_LOOPBACK_MODE_INCLUDE_TARGET_PROCESS_TREE :: u32(0)

AUDIOCLIENT_PROCESS_LOOPBACK_PARAMS :: struct {
	TargetProcessId:     win32.DWORD,
	ProcessLoopbackMode: u32,
}

AUDIOCLIENT_ACTIVATION_PARAMS :: struct {
	ActivationType:      u32,
	ProcessLoopbackParams: AUDIOCLIENT_PROCESS_LOOPBACK_PARAMS,
}

IUnknown_VTable :: struct {
	QueryInterface: proc "system" (this: rawptr, riid: ^win32.GUID, ppvObject: ^rawptr) -> win32.HRESULT,
	AddRef:         proc "system" (this: rawptr) -> u32,
	Release:        proc "system" (this: rawptr) -> u32,
}

IUnknown :: struct {
	vtbl: ^IUnknown_VTable,
}

com_release :: proc(obj: rawptr) {
	if obj != nil {
		u := cast(^IUnknown)obj
		u.vtbl.Release(obj)
	}
}

IPropertyStore_VTable :: struct {
	using base: IUnknown_VTable,
	GetCount:   proc "system" (this: ^IPropertyStore, cProps: ^win32.DWORD) -> win32.HRESULT,
	GetAt:      proc "system" (this: ^IPropertyStore, iProp: win32.DWORD, pkey: ^PROPERTYKEY) -> win32.HRESULT,
	GetValue:   proc "system" (this: ^IPropertyStore, key: ^PROPERTYKEY, pv: ^PROPVARIANT) -> win32.HRESULT,
	SetValue:   proc "system" (this: ^IPropertyStore, key: ^PROPERTYKEY, propvar: ^PROPVARIANT) -> win32.HRESULT,
	Commit:     proc "system" (this: ^IPropertyStore) -> win32.HRESULT,
}

IPropertyStore :: struct {
	vtbl: ^IPropertyStore_VTable,
}

IMMDevice_VTable :: struct {
	using base:        IUnknown_VTable,
	Activate:          proc "system" (this: ^IMMDevice, iid: ^win32.GUID, dwClsCtx: win32.DWORD, pActivationParams: ^PROPVARIANT, ppInterface: ^rawptr) -> win32.HRESULT,
	OpenPropertyStore: proc "system" (this: ^IMMDevice, stgmAccess: win32.DWORD, ppProperties: ^^IPropertyStore) -> win32.HRESULT,
	GetId:             proc "system" (this: ^IMMDevice, ppstrId: ^win32.LPWSTR) -> win32.HRESULT,
	GetState:          proc "system" (this: ^IMMDevice, pdwState: ^win32.DWORD) -> win32.HRESULT,
}

IMMDevice :: struct {
	vtbl: ^IMMDevice_VTable,
}

IMMDeviceCollection_VTable :: struct {
	using base: IUnknown_VTable,
	GetCount:   proc "system" (this: ^IMMDeviceCollection, pcDevices: ^u32) -> win32.HRESULT,
	Item:       proc "system" (this: ^IMMDeviceCollection, nDevice: u32, ppDevice: ^^IMMDevice) -> win32.HRESULT,
}

IMMDeviceCollection :: struct {
	vtbl: ^IMMDeviceCollection_VTable,
}

IMMDeviceEnumerator_VTable :: struct {
	using base:                            IUnknown_VTable,
	EnumAudioEndpoints:                    proc "system" (this: ^IMMDeviceEnumerator, dataFlow: EDataFlow, dwStateMask: win32.DWORD, ppDevices: ^^IMMDeviceCollection) -> win32.HRESULT,
	GetDefaultAudioEndpoint:               proc "system" (this: ^IMMDeviceEnumerator, dataFlow: EDataFlow, role: ERole, ppEndpoint: ^^IMMDevice) -> win32.HRESULT,
	GetDevice:                             proc "system" (this: ^IMMDeviceEnumerator, pwstrId: win32.LPCWSTR, ppDevice: ^^IMMDevice) -> win32.HRESULT,
	RegisterEndpointNotificationCallback:  proc "system" (this: ^IMMDeviceEnumerator, pClient: rawptr) -> win32.HRESULT,
	UnregisterEndpointNotificationCallback: proc "system" (this: ^IMMDeviceEnumerator, pClient: rawptr) -> win32.HRESULT,
}

IMMDeviceEnumerator :: struct {
	vtbl: ^IMMDeviceEnumerator_VTable,
}

IAudioClient_VTable :: struct {
	using base:          IUnknown_VTable,
	Initialize:          proc "system" (this: ^IAudioClient, ShareMode: AUDCLNT_SHAREMODE, StreamFlags: win32.DWORD, hnsBufferDuration: i64, hnsPeriodicity: i64, pFormat: ^WAVEFORMATEX, AudioSessionGuid: ^win32.GUID) -> win32.HRESULT,
	GetBufferSize:       proc "system" (this: ^IAudioClient, pNumBufferFrames: ^u32) -> win32.HRESULT,
	GetStreamLatency:    proc "system" (this: ^IAudioClient, phnsLatency: ^i64) -> win32.HRESULT,
	GetCurrentPadding:   proc "system" (this: ^IAudioClient, pNumPaddingFrames: ^u32) -> win32.HRESULT,
	IsFormatSupported:   proc "system" (this: ^IAudioClient, ShareMode: AUDCLNT_SHAREMODE, pFormat: ^WAVEFORMATEX, ppClosestMatch: ^^WAVEFORMATEX) -> win32.HRESULT,
	GetMixFormat:        proc "system" (this: ^IAudioClient, ppDeviceFormat: ^^WAVEFORMATEX) -> win32.HRESULT,
	GetDevicePeriod:     proc "system" (this: ^IAudioClient, phnsDefaultDevicePeriod: ^i64, phnsMinimumDevicePeriod: ^i64) -> win32.HRESULT,
	Start:               proc "system" (this: ^IAudioClient) -> win32.HRESULT,
	Stop:                proc "system" (this: ^IAudioClient) -> win32.HRESULT,
	Reset:               proc "system" (this: ^IAudioClient) -> win32.HRESULT,
	SetEventHandle:      proc "system" (this: ^IAudioClient, eventHandle: win32.HANDLE) -> win32.HRESULT,
	GetService:          proc "system" (this: ^IAudioClient, riid: ^win32.GUID, ppv: ^rawptr) -> win32.HRESULT,
}

IAudioClient :: struct {
	vtbl: ^IAudioClient_VTable,
}

IAudioCaptureClient_VTable :: struct {
	using base:        IUnknown_VTable,
	GetBuffer:         proc "system" (this: ^IAudioCaptureClient, ppData: ^[^]u8, pNumFramesToRead: ^u32, pdwFlags: ^win32.DWORD, pu64DevicePosition: ^u64, pu64QPCPosition: ^u64) -> win32.HRESULT,
	ReleaseBuffer:     proc "system" (this: ^IAudioCaptureClient, NumFramesRead: u32) -> win32.HRESULT,
	GetNextPacketSize: proc "system" (this: ^IAudioCaptureClient, pNumFramesInNextPacket: ^u32) -> win32.HRESULT,
}

IAudioCaptureClient :: struct {
	vtbl: ^IAudioCaptureClient_VTable,
}

IAudioRenderClient_VTable :: struct {
	using base:    IUnknown_VTable,
	GetBuffer:     proc "system" (this: ^IAudioRenderClient, NumFramesRequested: u32, ppData: ^[^]u8) -> win32.HRESULT,
	ReleaseBuffer: proc "system" (this: ^IAudioRenderClient, NumFramesWritten: u32, dwFlags: win32.DWORD) -> win32.HRESULT,
}

IAudioRenderClient :: struct {
	vtbl: ^IAudioRenderClient_VTable,
}

IAudioSessionControl_VTable :: struct {
	using base:                   IUnknown_VTable,
	GetState:                     proc "system" (this: ^IAudioSessionControl, pRetVal: ^u32) -> win32.HRESULT,
	GetDisplayName:               proc "system" (this: ^IAudioSessionControl, pRetVal: ^win32.LPWSTR) -> win32.HRESULT,
	SetDisplayName:               proc "system" (this: ^IAudioSessionControl, Value: win32.LPCWSTR, EventContext: ^win32.GUID) -> win32.HRESULT,
	GetIconPath:                  proc "system" (this: ^IAudioSessionControl, pRetVal: ^win32.LPWSTR) -> win32.HRESULT,
	SetIconPath:                  proc "system" (this: ^IAudioSessionControl, Value: win32.LPCWSTR, EventContext: ^win32.GUID) -> win32.HRESULT,
	GetGroupingParam:             proc "system" (this: ^IAudioSessionControl, pRetVal: ^win32.GUID) -> win32.HRESULT,
	SetGroupingParam:             proc "system" (this: ^IAudioSessionControl, Override: ^win32.GUID, EventContext: ^win32.GUID) -> win32.HRESULT,
	RegisterAudioSessionNotification:   proc "system" (this: ^IAudioSessionControl, NewNotifications: rawptr) -> win32.HRESULT,
	UnregisterAudioSessionNotification: proc "system" (this: ^IAudioSessionControl, NewNotifications: rawptr) -> win32.HRESULT,
}

IAudioSessionControl :: struct {
	vtbl: ^IAudioSessionControl_VTable,
}

IAudioSessionControl2_VTable :: struct {
	using session_base:              IAudioSessionControl_VTable,
	GetSessionIdentifier:            proc "system" (this: ^IAudioSessionControl2, pRetVal: ^win32.LPWSTR) -> win32.HRESULT,
	GetSessionInstanceIdentifier:    proc "system" (this: ^IAudioSessionControl2, pRetVal: ^win32.LPWSTR) -> win32.HRESULT,
	GetProcessId:                    proc "system" (this: ^IAudioSessionControl2, pRetVal: ^win32.DWORD) -> win32.HRESULT,
	IsSystemSoundsSession:           proc "system" (this: ^IAudioSessionControl2) -> win32.HRESULT,
	SetDuckingPreference:            proc "system" (this: ^IAudioSessionControl2, optOut: win32.BOOL) -> win32.HRESULT,
}

IAudioSessionControl2 :: struct {
	vtbl: ^IAudioSessionControl2_VTable,
}

IAudioSessionEnumerator_VTable :: struct {
	using base: IUnknown_VTable,
	GetCount:   proc "system" (this: ^IAudioSessionEnumerator, SessionCount: ^i32) -> win32.HRESULT,
	GetSession: proc "system" (this: ^IAudioSessionEnumerator, SessionCount: i32, Session: ^^IAudioSessionControl) -> win32.HRESULT,
}

IAudioSessionEnumerator :: struct {
	vtbl: ^IAudioSessionEnumerator_VTable,
}

IAudioSessionManager2_VTable :: struct {
	using base:                 IUnknown_VTable,
	GetAudioSessionControl:     proc "system" (this: ^IAudioSessionManager2, AudioSessionGuid: ^win32.GUID, StreamFlags: win32.DWORD, SessionControl: ^^IAudioSessionControl) -> win32.HRESULT,
	GetSimpleAudioVolume:       proc "system" (this: ^IAudioSessionManager2, AudioSessionGuid: ^win32.GUID, StreamFlags: win32.DWORD, AudioVolume: ^rawptr) -> win32.HRESULT,
	GetSessionEnumerator:       proc "system" (this: ^IAudioSessionManager2, SessionEnum: ^^IAudioSessionEnumerator) -> win32.HRESULT,
	RegisterSessionNotification:   proc "system" (this: ^IAudioSessionManager2, SessionNotification: rawptr) -> win32.HRESULT,
	UnregisterSessionNotification: proc "system" (this: ^IAudioSessionManager2, SessionNotification: rawptr) -> win32.HRESULT,
	RegisterDuckNotification:      proc "system" (this: ^IAudioSessionManager2, sessionID: win32.LPCWSTR, duckNotification: rawptr) -> win32.HRESULT,
	UnregisterDuckNotification:    proc "system" (this: ^IAudioSessionManager2, duckNotification: rawptr) -> win32.HRESULT,
}

IAudioSessionManager2 :: struct {
	vtbl: ^IAudioSessionManager2_VTable,
}

IAudioMeterInformation_VTable :: struct {
	using base:          IUnknown_VTable,
	GetPeakValue:        proc "system" (this: ^IAudioMeterInformation, pfPeak: ^f32) -> win32.HRESULT,
	GetMeteringChannelCount: proc "system" (this: ^IAudioMeterInformation, pnChannelCount: ^u32) -> win32.HRESULT,
	GetChannelsPeakValues:   proc "system" (this: ^IAudioMeterInformation, u32ChannelCount: u32, afPeakValues: [^]f32) -> win32.HRESULT,
	QueryHardwareSupport:    proc "system" (this: ^IAudioMeterInformation, pdwHardwareSupportMask: ^win32.DWORD) -> win32.HRESULT,
}

IAudioMeterInformation :: struct {
	vtbl: ^IAudioMeterInformation_VTable,
}

IActivateAudioInterfaceAsyncOperation_VTable :: struct {
	using base:        IUnknown_VTable,
	GetActivateResult: proc "system" (this: ^IActivateAudioInterfaceAsyncOperation, activateResult: ^win32.HRESULT, activatedInterface: ^^IUnknown) -> win32.HRESULT,
}

IActivateAudioInterfaceAsyncOperation :: struct {
	vtbl: ^IActivateAudioInterfaceAsyncOperation_VTable,
}

IActivateAudioInterfaceCompletionHandler_VTable :: struct {
	using base:        IUnknown_VTable,
	ActivateCompleted: proc "system" (this: ^IActivateAudioInterfaceCompletionHandler, activateOperation: ^IActivateAudioInterfaceAsyncOperation) -> win32.HRESULT,
}

IActivateAudioInterfaceCompletionHandler :: struct {
	vtbl: ^IActivateAudioInterfaceCompletionHandler_VTable,
}

IAudioPolicyConfigFactory_VTable :: struct {
	using base: IUnknown_VTable,
	_reserved_inspectable: [3]rawptr,
	_reserved_internal:    [19]rawptr,
	SetPersistedDefaultAudioEndpoint: proc "system" (
		this:      ^IAudioPolicyConfigFactory,
		processId: u32,
		flow:      EDataFlow,
		role:      ERole,
		deviceId:  HSTRING,
	) -> win32.HRESULT,
	GetPersistedDefaultAudioEndpoint: proc "system" (
		this:      ^IAudioPolicyConfigFactory,
		processId: u32,
		flow:      EDataFlow,
		role:      ERole,
		deviceId:  ^HSTRING,
	) -> win32.HRESULT,
	ClearAllPersistedApplicationDefaultEndpoints: proc "system" (this: ^IAudioPolicyConfigFactory) -> win32.HRESULT,
}

IAudioPolicyConfigFactory :: struct {
	vtbl: ^IAudioPolicyConfigFactory_VTable,
}
