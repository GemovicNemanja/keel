# Windows

How a menu bar app's windows open, where they go, how tall they are and how they take and hand on
the keyboard, which `KeelMacEdge`'s `WindowFollower` implements (record 0010). A menu bar app is an
accessory app, and macOS neither activates it for its own windows nor hands the keyboard between
them; these rules make up for both. Every rule here holds on macOS 15 and later and uses no
undeclared API.

| File | What it is |
|---|---|
| `README.md` | This contract. |

## Surfaces and snapshots

- **A surface** is one kind of window, named by a key distinct among the app's surfaces. The app
  declares its surfaces once, in the order their windows open; each has at most one window.
- **A snapshot** says, for each surface, the view it shows or none; which windows the person asked
  to come forward with the keyboard (raised); which ones the person closed; and whether it shows
  a system dialog for the person's press, such as an authentication prompt.
- **A window shows while a snapshot holds its view,** opening when it was not open and drawing the
  new view in the same window when it was. A view whose key names no surface opens nothing.
- **Only the person closes a window.** A window closes when a snapshot names it closed and holds
  no view for it. A snapshot that merely lacks the view, as one built while something failed for
  a moment, leaves the window showing what it last showed. A surface may close with its view
  instead, as a question its answer ends.
- **The close button decides nothing.** It sends the view's close, the app's own, and the window
  stays open until a later snapshot names it closed; a window showing what it last showed sends
  the close its view last gave. A view with no close lets the window close at once.
- **Becoming key** sends the view's own action each time the window takes the keyboard; a window
  showing what it last showed sends nothing.

## The window

- A titled window with a transparent title bar and a hidden title: the app draws its own title
  bar, with the system's controls over its start, and the content starts at the window's top,
  never under the title bar's safe area. A surface without controls shows none; no window zooms.
- It never hides when the app stops being the active one and is never released on close: only
  the person closes it. It moves by its background.
- **One root view.** The window's hosting view keeps one root; each snapshot's content is
  published to it and laid out at once. A new root view would be a new update in which SwiftUI
  runs no insertion or removal transition, so content shown by a condition would pop in rather
  than arrive on its own motion.

## Placement

The app gives three values: the tallest a window is (its bound), the margin it keeps above and
below on a low screen, and the cascade step, the height of the title bar it draws. Frames are in
screen points, inside a screen's visible frame.

- **Height.** As tall as the content, and no taller than the bound or the visible height less the
  margin above and below; never less than zero. A taller body scrolls inside the window, under a
  footer that stays in view.
- **A new window** sits centred across the visible frame with a quarter of the spare height, and
  at least the margin, above it, on whole points.
- **Cascade.** A new window whose frame would cover one of the app's open windows on the same
  screen steps from the frontmost one it covers: one step right and down from its top-left corner,
  again past any other open window whose top-left corner that lands within a step of. Where the
  screen ends first, the same steps go left and up instead; when neither way finds room, the first
  step is kept, inside the screen.
- **An open window** keeps its top edge and its leading edge where it can as its content grows or
  shrinks, and moves up, down, left or right only as far as staying wholly inside the visible
  frame takes. One the person moved stays where they put it until its size changes.
- **The screen.** A new window the person opened goes on the screen of the window their press was
  in, when that window shows; any other new window goes on the screen the person is working on,
  the one with the key window. An open window stays on its own screen, and its bound and frame
  come from that screen alone.
- **The press's window.** An action's window is the window of the press or key the system is
  handling as the action is sent: a mouse button or key event no more than one second old. An
  older event, or any other kind, names no window: the action came from a notification, a link
  or an answer the system gave later.

## Fitting

- A window is fitted to each snapshot's content as it arrives, and again whenever its content's
  own size changes, as a section the person opened inside it. That second fit runs at the run
  loop's next turn, once however many times the content reported the change, never inside the
  update that reported it.
- **Animated resize.** An open window on the screen whose height changes by a point or more takes
  its new frame on the system's own animated resize. A window opening, one off the screen, one
  the person is resizing, and every window under Reduce Motion take their size at once. A window
  never opens on an animation.
- The frames an animated resize passes through ask for no fit: a fit that finds the window on its
  way to the size it would give changes nothing, so a resize never feeds itself; a new size takes
  over. A size the content took while the resize ran is fitted at the next turn.

## The keyboard

- **Arrival.** A window comes forward with the keyboard exactly when a snapshot raises it, new or
  open. A new window that is not raised comes in front of every app without taking the keyboard;
  an open one that is not raised stays where it is.
- **Activation.** For a raised window the app activates ahead of the app in front, then makes the
  window key and orders it front. The cooperative activation is only a request, which macOS
  refuses an accessory app while another app is active; a menu bar app that closes its panel for
  the same action closes it after the raise, while the panel still holds the keyboard.
- **After the activation.** Activation completes after the raise returns, and the system then
  orders the app's windows itself. A window raised while the app was not active is made key and
  front again once the app has become active, once, while it still shows; a raise while the app
  was already active holds nothing.
- **A system dialog.** While a dialog a snapshot showed is up, the windows it is for float above
  other apps' windows, under the dialog, so the app the system hands the keyboard to does not
  cover them: the windows the same snapshot raised; otherwise the window the press was in, while
  it shows and is the app's; otherwise the frontmost of the app's windows showing. Once every
  dialog that is up has answered and the answer's snapshot has been followed, they go back to
  their own levels: at once, or, when the answer raised a window while the app was not active,
  once that activation completes. Each dialog counts once; an answer with none up changes nothing.
- **Handing on.** A window that closes while it holds the keyboard hands it to the frontmost of the
  app's other windows that shows and can take it, by the system's window order; with none, no
  window is made key.
