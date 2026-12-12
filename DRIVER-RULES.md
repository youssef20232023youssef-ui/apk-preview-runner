# Driver rules

A screenshot driver runs against a real server with real rows. Every rule here exists because a
run broke something by assuming a state it had not checked.

## 1. Prove identity on the destination screen before the final tap

Any step that changes state - approve, reject, edit, delete, register, pay - must:

1. navigate to the screen that will perform the action;
2. read the identifying value off **that screen** (the payment id, the child name, the row id);
3. compare it to the intended target;
4. abort, with a loud line in the log and no tap, when they differ.

Guessing by adjacency is not identity. A card on a list can be taller than the viewport, so "the
رفض under the id I saw a moment ago" is a guess: on 2026-12-13 it opened the reject screen for
PAY_JEZVNU4X7B instead of the intended row and rejected a real claim. The destination screen
printed the right id in plain sight; the driver never read it back.

`assert_identity <expected> <seen>` is in `lib-driver.sh`; call it before every confirm.

## 2. Push the driver, confirm the push, then dispatch

Twice a job was dispatched into a repo that did not have the script yet (exit 127), and once into
a clone that had not pulled.

## 3. A frame that is a launcher dialog is not a frame

Dismiss the ANR by its own buttons ("Wait", "Close app"), and if the app still is not on screen,
re-dispatch on a fresh emulator rather than retrying into a wedged one.

## 4. Tap by text, and say which one

A label can appear twice (a tab label and a card heading). Tabs: bottom-most match. A row's
action: the match nearest the row. If neither rule can be applied, do not tap.

## 5. Never decide a row that is evidence

Named claims stay untouched. If a flow needs a decided row, ask for a throwaway row to be seeded
and decide that one.
