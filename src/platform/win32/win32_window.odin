package win32_platform

import "base:runtime"
import win32 "core:sys/windows"
import plat "../"

foreign import shell32_tray "system:shell32.lib"
foreign import user32_tray  "system:user32.lib"

IDI_APP_ICON       :: uintptr(101)
WM_TRAYICON        :: win32.UINT(win32.WM_APP + 1)
TRAY_UID           :: u32(1)
TRAY_MENU_SHOW     :: uintptr(2001)
TRAY_MENU_EXIT     :: uintptr(2002)

NIM_ADD            :: win32.DWORD(0x00000000)
NIM_DELETE         :: win32.DWORD(0x00000002)
NIF_MESSAGE        :: win32.UINT(0x00000001)
NIF_ICON           :: win32.UINT(0x00000002)
NIF_TIP            :: win32.UINT(0x00000004)

NOTIFYICONDATAW :: struct {
	cbSize:           win32.DWORD,
	hWnd:             win32.HWND,
	uID:              win32.UINT,
	uFlags:           win32.UINT,
	uCallbackMessage: win32.UINT,
	hIcon:            win32.HICON,
	szTip:            [128]u16,
	dwState:          win32.DWORD,
	dwStateMask:      win32.DWORD,
	szInfo:           [256]u16,
	uTimeoutOrVer:    win32.UINT,
	szInfoTitle:      [64]u16,
	dwInfoFlags:      win32.DWORD,
	guidItem:         win32.GUID,
	hBalloonIcon:     win32.HICON,
}

@(default_calling_convention="system")
foreign shell32_tray {
	Shell_NotifyIconW :: proc(dwMessage: win32.DWORD, lpData: ^NOTIFYICONDATAW) -> win32.BOOL ---
}

@(default_calling_convention="system")
foreign user32_tray {
	CreatePopupMenu :: proc() -> win32.HMENU ---
	AppendMenuW     :: proc(hMenu: win32.HMENU, uFlags: win32.UINT, uIDNewItem: uintptr, lpNewItem: [^]u16) -> win32.BOOL ---
	TrackPopupMenu  :: proc(hMenu: win32.HMENU, uFlags: win32.UINT, x, y: i32, nReserved: i32, hWnd: win32.HWND, prcRect: rawptr) -> win32.BOOL ---
	DestroyMenu     :: proc(hMenu: win32.HMENU) -> win32.BOOL ---
}

Win32_Window :: struct {
	hwnd:       win32.HWND,
	icon:       win32.HICON,
	running:    bool,
	in_tray:    bool,
	tray_added: bool,
	width:      i32,
	height:     i32,

	pixels:     []u32,
	bmi:        win32.BITMAPINFO,

	input:      plat.Input_State,
	ctx:        runtime.Context,
}

@(private="file")
g_win: ^Win32_Window

@(private="file")
win32_resize_dib :: proc(w: ^Win32_Window, width, height: i32) {
	nw := max(i32(320), width)
	nh := max(i32(240), height)
	if nw == w.width && nh == w.height && len(w.pixels) > 0 {
		return
	}
	if len(w.pixels) > 0 {
		delete(w.pixels)
	}
	w.width = nw
	w.height = nh
	w.pixels = make([]u32, int(nw) * int(nh))

	w.bmi = {}
	w.bmi.bmiHeader.biSize = size_of(win32.BITMAPINFOHEADER)
	w.bmi.bmiHeader.biWidth = nw
	w.bmi.bmiHeader.biHeight = -nh
	w.bmi.bmiHeader.biPlanes = 1
	w.bmi.bmiHeader.biBitCount = 32
	w.bmi.bmiHeader.biCompression = win32.BI_RGB
}

@(private="file")
tray_add_icon :: proc(w: ^Win32_Window) {
	if w.tray_added || w.hwnd == nil {
		return
	}
	nid: NOTIFYICONDATAW
	nid.cbSize = size_of(NOTIFYICONDATAW)
	nid.hWnd = w.hwnd
	nid.uID = TRAY_UID
	nid.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP
	nid.uCallbackMessage = WM_TRAYICON
	nid.hIcon = w.icon

	tip := win32.L("PatchCable (Routing Active)")
	for i in 0 ..< len(nid.szTip) - 1 {
		if tip[i] == 0 { break }
		nid.szTip[i] = tip[i]
	}

	if Shell_NotifyIconW(NIM_ADD, &nid) {
		w.tray_added = true
	}
}

@(private="file")
tray_remove_icon :: proc(w: ^Win32_Window) {
	if !w.tray_added || w.hwnd == nil {
		return
	}
	nid: NOTIFYICONDATAW
	nid.cbSize = size_of(NOTIFYICONDATAW)
	nid.hWnd = w.hwnd
	nid.uID = TRAY_UID
	Shell_NotifyIconW(NIM_DELETE, &nid)
	w.tray_added = false
}

win32_window_minimize_to_tray :: proc(w: ^Win32_Window) {
	if w.hwnd == nil {
		return
	}
	tray_add_icon(w)
	win32.ShowWindow(w.hwnd, win32.SW_HIDE)
	w.in_tray = true
	plat.log_info("Minimized PatchCable to System Tray")
}

win32_window_restore_from_tray :: proc(w: ^Win32_Window) {
	if w.hwnd == nil {
		return
	}
	win32.ShowWindow(w.hwnd, win32.SW_SHOW)
	win32.ShowWindow(w.hwnd, win32.SW_RESTORE)
	win32.SetForegroundWindow(w.hwnd)
	tray_remove_icon(w)
	w.in_tray = false
	plat.log_info("Restored PatchCable from System Tray")
}

@(private="file")
show_tray_context_menu :: proc(hwnd: win32.HWND) {
	menu := CreatePopupMenu()
	if menu == nil {
		return
	}
	defer DestroyMenu(menu)

	MF_STRING :: win32.UINT(0x00000000)
	AppendMenuW(menu, MF_STRING, TRAY_MENU_SHOW, win32.L("Show PatchCable"))
	AppendMenuW(menu, MF_STRING, TRAY_MENU_EXIT, win32.L("Exit"))

	pt: win32.POINT
	win32.GetCursorPos(&pt)
	win32.SetForegroundWindow(hwnd)
	TPM_BOTTOMALIGN :: win32.UINT(0x0020)
	TPM_LEFTALIGN   :: win32.UINT(0x0000)
	TrackPopupMenu(menu, TPM_BOTTOMALIGN | TPM_LEFTALIGN, pt.x, pt.y, 0, hwnd, nil)
	win32.PostMessageW(hwnd, win32.WM_NULL, 0, 0)
}

@(private="file")
window_proc :: proc "system" (hwnd: win32.HWND, msg: win32.UINT, wparam: win32.WPARAM, lparam: win32.LPARAM) -> win32.LRESULT {
	if g_win == nil {
		return win32.DefWindowProcW(hwnd, msg, wparam, lparam)
	}
	context = g_win.ctx

	switch msg {
	case win32.WM_CLOSE, win32.WM_DESTROY:
		tray_remove_icon(g_win)
		g_win.running = false
		win32.PostQuitMessage(0)
		return 0

	case WM_TRAYICON:
		ev := win32.UINT(lparam & 0xFFFF)
		if ev == win32.WM_LBUTTONUP || ev == win32.WM_LBUTTONDBLCLK {
			win32_window_restore_from_tray(g_win)
		} else if ev == win32.WM_RBUTTONUP || ev == win32.WM_CONTEXTMENU {
			show_tray_context_menu(hwnd)
		}
		return 0

	case win32.WM_COMMAND:
		cmd := uintptr(win32.LOWORD(u32(wparam)))
		if cmd == TRAY_MENU_SHOW {
			win32_window_restore_from_tray(g_win)
			return 0
		} else if cmd == TRAY_MENU_EXIT {
			tray_remove_icon(g_win)
			g_win.running = false
			win32.PostQuitMessage(0)
			return 0
		}

	case win32.WM_ERASEBKGND:
		return 1

	case win32.WM_SIZE:
		nw := i32(win32.LOWORD(u32(lparam)))
		nh := i32(win32.HIWORD(u32(lparam)))
		if nw > 0 && nh > 0 {
			win32_resize_dib(g_win, nw, nh)
		}
		return 0

	case win32.WM_MOUSEMOVE:
		g_win.input.mouse_x = i32(i16(win32.LOWORD(u32(lparam))))
		g_win.input.mouse_y = i32(i16(win32.HIWORD(u32(lparam))))
		return 0

	case win32.WM_LBUTTONDOWN:
		g_win.input.mouse_x = i32(i16(win32.LOWORD(u32(lparam))))
		g_win.input.mouse_y = i32(i16(win32.HIWORD(u32(lparam))))
		g_win.input.left_down = true
		g_win.input.left_pressed = true
		win32.SetCapture(hwnd)
		return 0

	case win32.WM_LBUTTONUP:
		g_win.input.mouse_x = i32(i16(win32.LOWORD(u32(lparam))))
		g_win.input.mouse_y = i32(i16(win32.HIWORD(u32(lparam))))
		g_win.input.left_down = false
		g_win.input.left_released = true
		win32.ReleaseCapture()
		return 0

	case win32.WM_RBUTTONDOWN:
		g_win.input.mouse_x = i32(i16(win32.LOWORD(u32(lparam))))
		g_win.input.mouse_y = i32(i16(win32.HIWORD(u32(lparam))))
		g_win.input.right_down = true
		g_win.input.right_pressed = true
		return 0

	case win32.WM_RBUTTONUP:
		g_win.input.mouse_x = i32(i16(win32.LOWORD(u32(lparam))))
		g_win.input.mouse_y = i32(i16(win32.HIWORD(u32(lparam))))
		g_win.input.right_down = false
		g_win.input.right_released = true
		return 0

	case win32.WM_MOUSEWHEEL:
		delta := i16(win32.HIWORD(u32(wparam)))
		g_win.input.scroll_delta += f32(delta) / 120.0
		return 0

	case win32.WM_KEYDOWN:
		switch wparam {
		case win32.VK_F5, 'R':
			g_win.input.key_refresh = true
		case win32.VK_F1, 'H':
			g_win.input.key_help = true
		case 'S':
			if win32.GetKeyState(win32.VK_CONTROL) < 0 {
				g_win.input.key_save = true
			}
		case 'L':
			if win32.GetKeyState(win32.VK_CONTROL) < 0 {
				g_win.input.key_load = true
			}
		case win32.VK_ESCAPE:
			g_win.input.key_escape = true
		}
		return 0
	}

	return win32.DefWindowProcW(hwnd, msg, wparam, lparam)
}

win32_window_create :: proc(w: ^Win32_Window, title: string, width, height: i32) -> bool {
	w^ = {}
	w.ctx = context
	g_win = w

	hinst := win32.HINSTANCE(win32.GetModuleHandleW(nil))
	class_name := win32.LPCWSTR(win32.L("PatchCableWndClass"))

	w.icon = win32.HICON(win32.LoadImageW(
		hinst,
		transmute(win32.LPCWSTR)IDI_APP_ICON,
		win32.IMAGE_ICON,
		0, 0,
		win32.LR_DEFAULTSIZE,
	))
	if w.icon == nil {
		w.icon = win32.LoadIconA(nil, win32.IDI_APPLICATION)
	}

	wc := win32.WNDCLASSEXW{
		cbSize        = size_of(win32.WNDCLASSEXW),
		style         = win32.CS_HREDRAW | win32.CS_VREDRAW | win32.CS_OWNDC,
		lpfnWndProc   = window_proc,
		hInstance     = hinst,
		hIcon         = w.icon,
		hIconSm       = w.icon,
		hCursor       = win32.LoadCursorA(nil, win32.IDC_ARROW),
		lpszClassName = class_name,
	}
	win32.RegisterClassExW(&wc)

	rect := win32.RECT{0, 0, width, height}
	style := win32.WS_OVERLAPPEDWINDOW | win32.WS_VISIBLE
	win32.AdjustWindowRect(&rect, style, false)

	wtitle := win32.utf8_to_wstring(title, context.temp_allocator)
	w.hwnd = win32.CreateWindowExW(
		0,
		class_name,
		wtitle,
		style,
		win32.CW_USEDEFAULT, win32.CW_USEDEFAULT,
		rect.right - rect.left, rect.bottom - rect.top,
		nil, nil, hinst, nil,
	)
	if w.hwnd == nil {
		return false
	}

	win32_resize_dib(w, width, height)
	w.running = true
	return true
}

win32_window_destroy :: proc(w: ^Win32_Window) {
	tray_remove_icon(w)
	if w.hwnd != nil {
		win32.DestroyWindow(w.hwnd)
		w.hwnd = nil
	}
	if len(w.pixels) > 0 {
		delete(w.pixels)
		w.pixels = nil
	}
	if g_win == w {
		g_win = nil
	}
}

win32_window_poll_input :: proc(w: ^Win32_Window) -> plat.Input_State {
	w.input.left_pressed   = false
	w.input.left_released  = false
	w.input.right_pressed  = false
	w.input.right_released = false
	w.input.scroll_delta   = 0
	w.input.key_refresh    = false
	w.input.key_save       = false
	w.input.key_load       = false
	w.input.key_help       = false
	w.input.key_escape     = false

	msg: win32.MSG
	for win32.PeekMessageW(&msg, nil, 0, 0, win32.PM_REMOVE) {
		if msg.message == win32.WM_QUIT {
			w.running = false
		}
		win32.TranslateMessage(&msg)
		win32.DispatchMessageW(&msg)
	}
	return w.input
}

win32_window_framebuffer :: proc(w: ^Win32_Window) -> plat.Frame_Buffer {
	return plat.Frame_Buffer{
		pixels = w.pixels,
		width  = w.width,
		height = w.height,
	}
}

win32_window_present :: proc(w: ^Win32_Window) {
	if w.hwnd == nil || len(w.pixels) == 0 || w.in_tray {
		return
	}
	dc := win32.GetDC(w.hwnd)
	defer win32.ReleaseDC(w.hwnd, dc)

	win32.StretchDIBits(
		dc,
		0, 0, w.width, w.height,
		0, 0, w.width, w.height,
		raw_data(w.pixels),
		&w.bmi,
		win32.DIB_RGB_COLORS,
		win32.SRCCOPY,
	)
}
