# Implementation Plan

## 1. Document Purpose

This document defines the implementation plan for a tablet-based payment flow.
The app displays a payment QR code after the user presses a start button, and if **any new deposit event** is detected on the target account, the system treats it as **payment completed** and moves to the next screen.

This document is written for handoff to another development environment and is intentionally framework-agnostic at the architecture level, while including Flutter client considerations.

---

## 2. Product Summary

### User Flow
1. User sees the initial screen on a tablet.
2. User presses the **Start** button.
3. The app opens the QR payment screen.
4. Backend begins or continues polling the target bank account every **1–2 seconds**.
5. If at least one **new incoming deposit** is detected after the session start time, the system marks the payment as completed.
6. The tablet automatically moves to the next screen.

### Final Business Rule
- **Any new deposit event is treated as payment success.**
- Deposit amount and sender identity are **not validated**.

---

## 3. Core Assumptions

The implementation must follow these two assumptions without exception.

1. **This account is effectively dedicated to this flow only.**
   - The account must not be used by other services, automated transfers, refunds, or unrelated deposits.
   - The reliability of this flow depends on the account being operationally isolated.

2. **If at least one new deposit is detected, it is always treated as success.**
   - No amount check.
   - No sender check.
   - No order matching.
   - No reconciliation logic in MVP scope.

---

## 4. Scope

### In Scope
- Tablet start screen
- QR payment screen
- Session creation and expiration
- Backend account polling every 1–2 seconds
- Payment session state transition based on new incoming deposit detection
- Auto-navigation to the next screen when payment is detected
- Basic timeout / reset handling
- Logging for session state changes

### Out of Scope
- Amount verification
- Sender verification
- Virtual account issuance
- Webhook-based payment settlement
- Refund flow
- Receipt / tax invoice flow
- Multi-session concurrency on one account
- Financial reconciliation or accounting correctness

---

## 5. System Overview

## Architecture Summary
- **Tablet App (Flutter)**
  - Displays UI
  - Starts payment session
  - Shows QR code
  - Polls session status from backend
  - Moves to next screen when backend marks session as paid

- **Backend Service**
  - Creates and manages payment sessions
  - Polls the bank account every 1–2 seconds
  - Detects new incoming deposits after session start time
  - Marks session as `PAID`
  - Exposes session status API to client

- **Bank Account / Account Query Integration**
  - Backend queries transaction history or account activity
  - Incoming deposit events are detected from transaction data

---

## 6. High-Level Sequence

```text
[Tablet]
Initial Screen
  -> User taps Start
  -> Create payment session
  -> Show QR screen
  -> Poll session status every 1 sec

[Backend]
Create session
Store session start time
Begin / continue account polling every 1–2 sec
Check for new incoming deposits after session start time
If found -> mark session PAID

[Tablet]
Receive PAID status
Auto navigate to next screen
```

---

## 7. Functional Requirements

## 7.1 Start Screen
- The tablet must display an initial screen with a **Start** button.
- When the Start button is pressed:
  - A new payment session must be created.
  - The QR payment screen must open.

## 7.2 QR Payment Screen
- The QR screen must display:
  - Payment QR code
  - Payment guidance text
  - Optional waiting/loading indicator
- The QR should remain visible until one of the following occurs:
  - Payment detected
  - Session expired
  - User exits/reset flow

## 7.3 Deposit Detection Rule
- Backend must query the target account every **1 or 2 seconds**.
- Detection rule:
  - If there exists **any new incoming deposit transaction** with a transaction time greater than the payment session start time, then mark the payment session as completed.
- The following must **not** be checked in MVP:
  - Deposit amount
  - Sender name
  - Sender account
  - Reference text

## 7.4 Payment Completion Handling
- Once a session is marked as `PAID`:
  - Client must automatically move to the next screen.
  - The session must not be reprocessed again.
  - Duplicate detections for the same session must be ignored.

## 7.5 Session Timeout
- A payment session should have a timeout.
- Recommended timeout: **180 seconds**.
- If the timeout is reached without a new deposit event:
  - Session status becomes `EXPIRED`
  - Tablet returns to initial screen or shows retry action

---

## 8. State Model

Recommended session states:

| State | Description |
|---|---|
| `WAITING` | QR is displayed and system is waiting for deposit detection |
| `PAID` | New incoming deposit detected after session start time |
| `DONE` | Client completed transition to next screen |
| `EXPIRED` | Session timed out without payment detection |
| `CANCELLED` | Optional manual reset / admin termination |

### State Transition

```text
IDLE
 -> WAITING
 -> PAID
 -> DONE

WAITING
 -> EXPIRED

WAITING
 -> CANCELLED
```

### Transition Rules
- `WAITING -> PAID`
  - Triggered by backend deposit detection
- `PAID -> DONE`
  - Triggered by client after successful next-screen transition or backend finalization
- `WAITING -> EXPIRED`
  - Triggered by timeout

---

## 9. Session Data Model

Recommended payment session object:

```json
{
  "session_id": "uuid",
  "status": "WAITING",
  "account_id": "dedicated_account_01",
  "started_at": "2026-04-04T14:00:00+09:00",
  "paid_at": null,
  "expired_at": null,
  "last_seen_tx_key": null,
  "detected_tx_key": null,
  "client_device_id": "tablet_01"
}
```

### Field Notes
- `session_id`: unique session identifier
- `status`: session state
- `account_id`: identifier for the monitored account
- `started_at`: 기준 시각, 이후에 발생한 입금만 인정
- `last_seen_tx_key`: optional anti-duplication tracking field
- `detected_tx_key`: transaction key that triggered completion
- `client_device_id`: tablet identifier for logging / management

---

## 10. Backend Responsibilities

## 10.1 Session Management
Backend must:
- Create new payment sessions
- Store session state
- Expose session status to client
- Expire stale sessions
- Prevent duplicate processing after payment completion

## 10.2 Account Polling Worker
Backend must:
- Poll the target account every **1–2 seconds**
- Fetch recent transaction activity
- Filter only **incoming deposit** records
- Compare transaction timestamp against `session.started_at`
- Mark active session as `PAID` when a qualifying event is found

## 10.3 Detection Logic
Minimum detection condition:

```text
transaction.type == incoming_deposit
AND transaction.timestamp > session.started_at
```

No further validation in MVP.

## 10.4 Duplicate Prevention
Backend must ensure:
- One session is completed only once
- Same detected transaction does not repeatedly trigger state update
- After session becomes `PAID`, polling result should no longer affect that session

---

## 11. Client Responsibilities (Flutter)

## 11.1 Client Flow
Flutter app responsibilities:
- Render start screen
- Call backend to create payment session
- Render QR payment screen
- Poll session status every **1 second**
- Automatically navigate to next screen when status becomes `PAID`
- Handle timeout and reset UI

## 11.2 Flutter Screen Structure
Recommended screens:
- `StartScreen`
- `PaymentQrScreen`
- `PaymentCompleteScreen` or next business screen

## 11.3 Client Polling Strategy
Client should not query bank data directly.
Client only polls backend session state.

Recommended:
- Session status polling interval: **1 second**
- Stop polling when:
  - status = `PAID`
  - status = `EXPIRED`
  - screen is disposed

## 11.4 UI States on QR Screen
Suggested UI states:
- `loading session`
- `waiting for deposit`
- `payment detected`
- `expired`
- `error`

---

## 12. Recommended APIs

## 12.1 Create Payment Session
**POST** `/payment-sessions`

### Request
```json
{
  "client_device_id": "tablet_01"
}
```

### Response
```json
{
  "session_id": "sess_123",
  "status": "WAITING",
  "qr_value": "<payment qr payload>",
  "expires_in_sec": 180,
  "started_at": "2026-04-04T14:00:00+09:00"
}
```

---

## 12.2 Get Session Status
**GET** `/payment-sessions/{session_id}`

### Response
```json
{
  "session_id": "sess_123",
  "status": "WAITING",
  "paid_at": null,
  "expires_in_sec": 132
}
```

### Paid Example
```json
{
  "session_id": "sess_123",
  "status": "PAID",
  "paid_at": "2026-04-04T14:00:17+09:00"
}
```

---

## 12.3 Finalize Session (Optional)
**POST** `/payment-sessions/{session_id}/complete`

Used when client has finished moving to next screen and backend should mark the session as `DONE`.

### Response
```json
{
  "session_id": "sess_123",
  "status": "DONE"
}
```

---

## 12.4 Cancel Session (Optional)
**POST** `/payment-sessions/{session_id}/cancel`

Used for reset / manual operator interruption.

---

## 13. Polling Worker Design

## 13.1 Recommended Strategy
- Poll interval: **1–2 seconds**
- Scope: only active sessions in `WAITING`
- Read latest transaction history from the account provider
- Detect only transactions occurring after `started_at`

## 13.2 Worker Pseudocode

```pseudo
loop every 1 or 2 seconds:
  activeSessions = find sessions where status == WAITING

  if activeSessions is empty:
    continue

  transactions = fetch recent account transactions

  for each session in activeSessions:
    for each tx in transactions:
      if tx is incoming deposit
         and tx.timestamp > session.started_at:
            mark session as PAID
            save detected_tx_key
            break
```

## 13.3 Important Operational Constraint
For MVP, **only one active payment session per monitored account is strongly recommended**.

Reason:
- Since there is no amount matching or sender matching,
- concurrent sessions on the same account create ambiguity,
- and a single deposit could incorrectly complete the wrong session.

---

## 14. QR Strategy

This document does not prescribe a single QR generation method, but the QR shown on the tablet must contain the payment target information that leads the user to send money to the monitored account.

Possible implementations:
- Bank account transfer QR payload
- Kakao / payment app deep link or compatible transfer QR
- Static account transfer instructions encoded as QR

### QR Requirement
- The QR must be stable and render correctly on tablet display.
- The QR value used for MVP does **not** need session-level personalization.
- Since payment success is determined only by account activity, the QR content can be fixed for the dedicated account.

---

## 15. Error and Exception Handling

## 15.1 Backend Polling Failure
If backend fails to query the account:
- Keep session in `WAITING`
- Log the failure
- Retry on next polling cycle
- If repeated failures exceed threshold, optionally raise monitoring alert

## 15.2 Client Network Failure
If tablet cannot reach backend:
- Show retrying state
- Do not auto-complete locally
- Resume polling when network restores

## 15.3 Duplicate Deposit Events
If multiple deposits are received:
- First qualifying new deposit completes the session
- All later deposits are ignored for that session

## 15.4 Unexpected External Deposit
Because amount and sender are not checked, **any unrelated deposit can complete the flow**.
This is accepted by product design and must be clearly acknowledged by all stakeholders.

---

## 16. Logging Requirements

Recommended logs:
- Session created
- QR screen entered
- Polling cycle executed
- Deposit detected
- Session marked `PAID`
- Session expired
- Session completed / cancelled
- Account query failure

Recommended fields:
- `session_id`
- `client_device_id`
- `account_id`
- `status_before`
- `status_after`
- `timestamp`
- `detected_tx_key`

---

## 17. Analytics / Monitoring

Recommended monitoring items:
- Number of created sessions
- Number of paid sessions
- Number of expired sessions
- Average time from `WAITING` to `PAID`
- Backend account polling success/failure rate
- Client polling success/failure rate

---

## 18. Security / Operational Notes

This is not a standard payment verification model.
It is a **deposit-triggered progression model**.

Operational precautions:
- Use a dedicated account only
- Do not run unrelated deposits through the same account
- Avoid concurrent sessions if using a single account
- Maintain clear stakeholder agreement that false positives are possible if the account is not isolated

---

## 19. Test Scenarios

## 19.1 Happy Path
1. User presses Start
2. QR screen appears
3. New deposit occurs after session start
4. Backend detects deposit within 1–2 seconds
5. Session becomes `PAID`
6. Tablet moves to next screen

## 19.2 No Deposit
1. User presses Start
2. QR screen appears
3. No deposit occurs within timeout window
4. Session becomes `EXPIRED`
5. Tablet returns to initial state

## 19.3 Unrelated Deposit Still Completes Flow
1. Session is active
2. An unrelated incoming deposit occurs on the monitored account
3. Backend detects the deposit
4. Session becomes `PAID`
5. This is treated as expected behavior under current product rules

## 19.4 Backend Polling Temporary Failure
1. Session is active
2. One or more polling cycles fail
3. Backend retries on next cycle
4. When account query succeeds and deposit is present, session completes

## 19.5 Duplicate Poll Reads Same Transaction
1. Session becomes `PAID` after deposit detection
2. Same transaction appears again in next account query
3. Backend ignores duplicate trigger

---

## 20. Recommended MVP Decisions

For first release, the following decisions are recommended:

- Single dedicated account
- Single active session at a time per account
- Backend account polling every **2 seconds** by default
- Client session polling every **1 second**
- Session timeout of **180 seconds**
- Auto transition to next screen when session becomes `PAID`
- Logging enabled from first implementation

---

## 21. Non-Goals for This Version

The following should be explicitly deferred:
- Correct payment amount validation
- Sender identity validation
- Multiple simultaneous users on one account
- Settlement / reconciliation tooling
- Admin dashboard
- Push-based payment completion event model
- Multi-account load balancing

---

## 22. Open Questions for Implementation Team

These should be finalized during engineering kickoff:

1. Which account query provider / banking integration will be used?
2. Will backend poll every 1 second or 2 seconds in production?
3. What is the final session timeout value?
4. Should the next screen open automatically or after a very short success state?
5. Will there be a manual reset action on tablet?
6. Is one active session per device enough, or is multi-device support needed later?
7. How will QR payload be generated or stored?

---

## 23. Final Implementation Rule

The final system rule is intentionally simple:

```text
When the tablet displays the QR screen,
if any new incoming deposit is detected on the dedicated account
after the session start time,
the system immediately treats payment as complete
and moves to the next screen.
```

