/* The Mac headers, for both builds of this code:
     - classic 68k Mac OS (Retro68, mac68k/CMakeLists.txt)
     - Carbon on Mac OS X 10.4/10.5, PowerPC and Intel (Xcode 3, macosx-ppc/)
   plus the few helpers that differ between them. */
#ifndef ACID_MACHDR_H
#define ACID_MACHDR_H

#if defined(__MACH__)
#include <Carbon/Carbon.h>
#define ACID_CARBON 1
#ifndef pascal
#define pascal          /* Mach-O has no Pascal calling convention; the callbacks are plain C */
#endif
#else
#include <Quickdraw.h>
#include <Fonts.h>
#include <Windows.h>
#include <Menus.h>
#include <TextEdit.h>
#include <Dialogs.h>
#include <Events.h>
#include <Devices.h>
#include <ToolUtils.h>
#include <Gestalt.h>
#include <AppleEvents.h>
#include <Memory.h>
#include <Resources.h>
#include <Sound.h>
#include <Files.h>
#include <OSUtils.h>
#if defined(TARGET_API_MAC_CARBON) && TARGET_API_MAC_CARBON
#define ACID_CARBON 1
#include <Navigation.h>
#else
#define ACID_CARBON 0
#include <StandardFile.h>
#endif
#endif

#if ACID_CARBON
#define AcidSetPortWindow(w)      SetPortWindowPort(w)
#define AcidWindowKind(w)         GetWindowKind(w)
#define AcidDialogWindow(d)       GetDialogWindow(d)
#define AcidRowBytes(pm)          GetPixRowBytes(pm)
#define AcidEnableItem(m, i)      EnableMenuItem(m, i)
#define AcidDisableItem(m, i)     DisableMenuItem(m, i)
#define AcidCheckItem(m, i, on)   CheckMenuItem(m, i, on)
#define AcidAEUPP(f)              NewAEEventHandlerUPP(f)
#define AcidControlUPP(f)         NewControlActionUPP(f)
#if defined(__MACH__)
#define AcidSndHandle(h)          ((SndListHandle)(h))
#else
#define AcidSndHandle(h)          (h)
#endif
static __inline__ void AcidScreenBounds(Rect *r) { BitMap bm; GetQDGlobalsScreenBits(&bm); *r = bm.bounds; }
static __inline__ void AcidWindowBounds(WindowPtr w, Rect *r) { GetWindowPortBounds(w, r); }
static __inline__ void AcidValidWindow(WindowPtr w) { Rect r; GetWindowPortBounds(w, &r); ValidWindowRect(w, &r); }
#else
#define AcidSetPortWindow(w)      SetPort(w)
#define AcidWindowKind(w)         (((WindowPeek)(w))->windowKind)
#define AcidDialogWindow(d)       (d)
#define AcidRowBytes(pm)          ((**(pm)).rowBytes & 0x3FFF)
#define AcidEnableItem(m, i)      EnableItem(m, i)
#define AcidDisableItem(m, i)     DisableItem(m, i)
#define AcidCheckItem(m, i, on)   CheckItem(m, i, on)
#define AcidAEUPP(f)              ((AEEventHandlerUPP)(f))
#define AcidControlUPP(f)         ((ControlActionUPP)(f))
#define AcidSndHandle(h)          (h)
static __inline__ void AcidScreenBounds(Rect *r) { *r = qd.screenBits.bounds; }
static __inline__ void AcidWindowBounds(WindowPtr w, Rect *r) { *r = w->portRect; }
static __inline__ void AcidValidWindow(WindowPtr w) { ValidRect(&w->portRect); }
#endif

#endif
