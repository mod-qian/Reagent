# Reagent

Chemical product safety and handling verification on the Stacks blockchain. Reagent provides a tamper-evident ledger for hazard profiles, batch purity assay records, and transport compliance — unifying the full lifecycle of a hazardous reagent from manufacture through delivery.

---

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Architecture](#architecture)
- [Contract Functions](#contract-functions)
  - [Admin Management](#admin-management)
  - [Reagent Registry](#reagent-registry)
  - [Batch Management](#batch-management)
  - [Shipment and Transport Compliance](#shipment-and-transport-compliance)
  - [Recall Management](#recall-management)
  - [Incident Reporting](#incident-reporting)
  - [Read-Only Queries](#read-only-queries)
- [Role System](#role-system)
- [Constants and Enumerations](#constants-and-enumerations)
- [Error Codes](#error-codes)
- [Installation](#installation)
- [Deployment](#deployment)
- [Usage Examples](#usage-examples)
- [Security Considerations](#security-considerations)

---

## Overview

Reagent is a Clarity smart contract deployed on the Stacks blockchain that serves as an authoritative, immutable registry for chemical reagent safety and logistics data. It is designed for manufacturers, independent certifiers, licensed handlers, and regulatory bodies that need a shared, auditable source of truth for:

- GHS/UN hazard classification and safety data for registered chemicals
- Production batch purity assay results with independent certification
- Hazardous goods shipment tracking with cold-chain excursion logging
- Batch recall and incident reporting

All data written to the contract is permanently stored on-chain and cannot be altered retroactively, providing a verifiable audit trail for compliance and liability purposes.

---

## Features

**Hazard Profile Registry**
Register chemicals with full GHS hazard profiles including primary and secondary hazard classes, flash point, storage temperature ranges, UN transport numbers, PPE requirements, and first-aid notes. Each chemical is indexed by both an auto-incremented ID and its CAS registry number.

**Batch Purity Tracking**
Record production lots with quantitative purity and water content data expressed in parts-per-million (0–1,000,000 ppm), the assay method used, quantity, storage location, and expiry block height. Batches must be independently certified before they may be dispensed or shipped.

**Independent Certification Workflow**
Designated certifier principals review and approve or reject batches. Only approved batches can be dispatched, enforcing a segregation of duties between manufacturers and quality certifiers.

**Transport Compliance**
Initiate hazardous-goods shipments with full ADR/DOT compliance flags, UN transport class verification, temperature control parameters, and carrier assignment. Shipments follow a defined status lifecycle: Pending, In-Transit, Delivered, Rejected, or Recalled.

**Cold-Chain Excursion Logging**
Certified handlers can log temperature excursion events against active, temperature-controlled shipments, creating a timestamped record of any deviations from the specified range.

**Recall Management**
Administrators can issue batch-level recalls with reason and scope descriptors, and can force-recall individual in-flight shipments. Recalled status is reflected immediately in compliance summary queries.

**Incident Reporting**
Any party can file incident reports linked to a reagent, batch, and/or shipment with incident type, severity level (1–4), and description. Administrators resolve incidents and timestamp the resolution on-chain.

**Compliance Summary Query**
A single read-only call returns a combined compliance snapshot for any batch: reagent name, CAS number, UN number, hazard class, purity, approval status, recall status, and expiry status.

---

## Architecture

```
CONTRACT-OWNER
      |
   admins
   /     \
certifiers  certified-handlers
   |               |
(approve       (dispense,
 batches)       ship, log
                excursions)

reagents  -->  batches  -->  shipments
                  |               |
               recalls     temp-excursions
                  |
              incidents
```

Data is organized into the following on-chain maps:

| Map | Key | Purpose |
|---|---|---|
| `admins` | principal | Authorized administrators |
| `certifiers` | principal | Principals authorized to certify batches |
| `certified-handlers` | principal | Licensed handlers and carriers |
| `reagents` | reagent-id | Chemical identity and hazard profiles |
| `reagent-by-cas` | cas-number | CAS-number to reagent-id index |
| `batches` | batch-id | Production lot purity and certification records |
| `batch-by-lot` | lot-number | Lot-number to batch-id index |
| `shipments` | shipment-id | Transport compliance records |
| `temp-excursions` | shipment-id, excursion-index | Cold-chain deviation events |
| `shipment-excursion-count` | shipment-id | Excursion counter per shipment |
| `incidents` | incident-id | Hazard and safety incident reports |
| `recalls` | batch-id | Batch recall records |

---

## Contract Functions

### Admin Management

---

#### `add-admin`

```clarity
(define-public (add-admin (new-admin principal)) ...)
```

Grants admin privileges to a principal. Only the contract owner or an existing admin may call this function.

| Parameter | Type | Description |
|---|---|---|
| new-admin | principal | The principal to be granted admin rights |

Returns `(ok true)` on success.

---

#### `remove-admin`

```clarity
(define-public (remove-admin (target principal)) ...)
```

Revokes admin privileges from a principal. Only the contract owner may call this function.

| Parameter | Type | Description |
|---|---|---|
| target | principal | The admin principal to remove |

Returns `(ok true)` on success.

---

#### `add-certifier`

```clarity
(define-public (add-certifier (new-certifier principal)) ...)
```

Grants batch certification authority to a principal. Requires admin or owner.

| Parameter | Type | Description |
|---|---|---|
| new-certifier | principal | The principal to be granted certifier rights |

Returns `(ok true)` on success.

---

#### `remove-certifier`

```clarity
(define-public (remove-certifier (target principal)) ...)
```

Revokes batch certification authority from a principal. Requires admin or owner.

| Parameter | Type | Description |
|---|---|---|
| target | principal | The certifier principal to remove |

Returns `(ok true)` on success.

---

#### `add-certified-handler`

```clarity
(define-public (add-certified-handler (handler principal)) ...)
```

Grants certified handler status to a principal, permitting them to dispense from batches, initiate shipments, and log temperature excursions. Requires admin or owner.

| Parameter | Type | Description |
|---|---|---|
| handler | principal | The principal to be registered as a certified handler |

Returns `(ok true)` on success.

---

#### `remove-certified-handler`

```clarity
(define-public (remove-certified-handler (handler principal)) ...)
```

Revokes certified handler status. Requires admin or owner.

| Parameter | Type | Description |
|---|---|---|
| handler | principal | The certified handler principal to remove |

Returns `(ok true)` on success.

---

### Reagent Registry

---

#### `register-reagent`

```clarity
(define-public (register-reagent
    (name                      (string-ascii 64))
    (cas-number                (string-ascii 16))
    (hazard-class              uint)
    (secondary-hazards         (list 4 uint))
    (flash-point-c             int)
    (min-storage-c             int)
    (max-storage-c             int)
    (requires-inert-atmosphere bool)
    (requires-refrigeration    bool)
    (ppe-required              (string-ascii 128))
    (first-aid-notes           (string-ascii 256))
    (un-number                 (string-ascii 8))
  ) ...)
```

Registers a new chemical reagent with its full GHS hazard profile. The CAS number must be unique across all registered reagents. Requires admin or owner. Returns the new `reagent-id` as `(ok uint)`.

| Parameter | Type | Description |
|---|---|---|
| name | string-ascii 64 | Chemical name |
| cas-number | string-ascii 16 | CAS registry number, e.g. `"7664-93-9"` |
| hazard-class | uint | Primary GHS hazard class (1–9) |
| secondary-hazards | list of up to 4 uint | Secondary hazard classes |
| flash-point-c | int | Flash point in degrees Celsius |
| min-storage-c | int | Minimum storage temperature in degrees Celsius |
| max-storage-c | int | Maximum storage temperature in degrees Celsius |
| requires-inert-atmosphere | bool | Whether inert atmosphere storage is required |
| requires-refrigeration | bool | Whether refrigeration is required |
| ppe-required | string-ascii 128 | Personal protective equipment requirements |
| first-aid-notes | string-ascii 256 | First aid instructions |
| un-number | string-ascii 8 | UN transport number, e.g. `"UN1830"` |

---

#### `update-reagent-safety`

```clarity
(define-public (update-reagent-safety
    (reagent-id      uint)
    (ppe-required    (string-ascii 128))
    (first-aid-notes (string-ascii 256))
    (min-storage-c   int)
    (max-storage-c   int)
  ) ...)
```

Updates the safety-relevant fields of an existing reagent record. Used when PPE guidance or storage requirements are revised following new risk assessments. Requires admin or owner.

| Parameter | Type | Description |
|---|---|---|
| reagent-id | uint | ID of the reagent to update |
| ppe-required | string-ascii 128 | Updated PPE requirements |
| first-aid-notes | string-ascii 256 | Updated first-aid instructions |
| min-storage-c | int | Updated minimum storage temperature |
| max-storage-c | int | Updated maximum storage temperature |

Returns `(ok true)` on success.

---

#### `deactivate-reagent`

```clarity
(define-public (deactivate-reagent (reagent-id uint)) ...)
```

Soft-deactivates a reagent, setting its `active` flag to `false`. All historical data is preserved. Requires admin or owner.

| Parameter | Type | Description |
|---|---|---|
| reagent-id | uint | ID of the reagent to deactivate |

Returns `(ok true)` on success.

---

### Batch Management

---

#### `record-batch`

```clarity
(define-public (record-batch
    (reagent-id        uint)
    (lot-number        (string-ascii 32))
    (expiry-block      uint)
    (purity-ppm        uint)
    (water-content-ppm uint)
    (assay-method      (string-ascii 64))
    (quantity-kg       uint)
    (storage-location  (string-ascii 64))
    (notes             (string-ascii 256))
  ) ...)
```

Records a new production batch for a registered reagent. The lot number must be globally unique. Purity and water content are expressed in parts-per-million (0–1,000,000). The expiry block must be in the future. Any principal may record a batch provided the reagent exists. Returns the new `batch-id` as `(ok uint)`.

| Parameter | Type | Description |
|---|---|---|
| reagent-id | uint | ID of the parent reagent |
| lot-number | string-ascii 32 | Unique production lot identifier |
| expiry-block | uint | Stacks block height at which the batch expires |
| purity-ppm | uint | Measured purity in parts-per-million (max 1,000,000) |
| water-content-ppm | uint | Water content in parts-per-million |
| assay-method | string-ascii 64 | Analytical method used, e.g. `"HPLC"`, `"GC-MS"` |
| quantity-kg | uint | Total quantity produced (in grams for sub-kilogram precision) |
| storage-location | string-ascii 64 | Current storage location |
| notes | string-ascii 256 | Additional batch notes |

---

#### `certify-batch`

```clarity
(define-public (certify-batch (batch-id uint) (approve bool)) ...)
```

Allows a designated certifier to approve or reject a batch after independent verification. A batch may only be certified once. Only principals with the certifier role may call this function.

| Parameter | Type | Description |
|---|---|---|
| batch-id | uint | ID of the batch to certify |
| approve | bool | `true` to approve, `false` to reject |

Returns `(ok true)` on success.

---

#### `dispense-from-batch`

```clarity
(define-public (dispense-from-batch (batch-id uint) (quantity-kg uint)) ...)
```

Decrements the remaining quantity of an approved batch by the dispensed amount. The batch must be approved and have sufficient remaining quantity. Only certified handlers may call this function.

| Parameter | Type | Description |
|---|---|---|
| batch-id | uint | ID of the batch to dispense from |
| quantity-kg | uint | Quantity to dispense (same unit as `quantity-kg` on the batch) |

Returns `(ok true)` on success.

---

### Shipment and Transport Compliance

---

#### `initiate-shipment`

```clarity
(define-public (initiate-shipment
    (batch-id        uint)
    (carrier         principal)
    (recipient       principal)
    (origin          (string-ascii 64))
    (destination     (string-ascii 64))
    (quantity-kg     uint)
    (transport-class uint)
    (adr-compliant   bool)
    (temp-controlled bool)
    (min-temp-c      int)
    (max-temp-c      int)
    (tracking-ref    (string-ascii 64))
  ) ...)
```

Creates a new shipment record for a certified batch. The calling shipper and the assigned carrier must both be registered certified handlers. The batch must be approved and have sufficient remaining quantity. If `temp-controlled` is `true`, a valid temperature range must be provided. Returns the new `shipment-id` as `(ok uint)`.

| Parameter | Type | Description |
|---|---|---|
| batch-id | uint | ID of the batch being shipped |
| carrier | principal | Certified handler acting as the carrier |
| recipient | principal | Intended recipient of the shipment |
| origin | string-ascii 64 | Origin location description |
| destination | string-ascii 64 | Destination location description |
| quantity-kg | uint | Quantity being shipped |
| transport-class | uint | UN transport hazard class (1–9) |
| adr-compliant | bool | Whether ADR/DOT dangerous goods compliance has been verified |
| temp-controlled | bool | Whether temperature-controlled transport is required |
| min-temp-c | int | Minimum allowed transport temperature in degrees Celsius |
| max-temp-c | int | Maximum allowed transport temperature in degrees Celsius |
| tracking-ref | string-ascii 64 | External tracking reference number |

---

#### `mark-in-transit`

```clarity
(define-public (mark-in-transit (shipment-id uint)) ...)
```

The assigned carrier calls this function to confirm pickup and transition the shipment status from Pending to In-Transit. Only the carrier principal recorded on the shipment may call this function.

| Parameter | Type | Description |
|---|---|---|
| shipment-id | uint | ID of the shipment to update |

Returns `(ok true)` on success.

---

#### `confirm-delivery`

```clarity
(define-public (confirm-delivery (shipment-id uint)) ...)
```

The recipient confirms successful delivery, transitioning the shipment status to Delivered and recording the delivery block height. Only the recipient principal recorded on the shipment may call this function. The shipment must be In-Transit.

| Parameter | Type | Description |
|---|---|---|
| shipment-id | uint | ID of the shipment to confirm |

Returns `(ok true)` on success.

---

#### `reject-shipment`

```clarity
(define-public (reject-shipment (shipment-id uint) (reason (string-ascii 128))) ...)
```

The recipient rejects the shipment, recording the rejection reason on-chain. Only the recipient principal recorded on the shipment may call this function. The shipment must be In-Transit.

| Parameter | Type | Description |
|---|---|---|
| shipment-id | uint | ID of the shipment to reject |
| reason | string-ascii 128 | Reason for rejection, e.g. damaged packaging or missing documentation |

Returns `(ok true)` on success.

---

#### `log-temp-excursion`

```clarity
(define-public (log-temp-excursion
    (shipment-id     uint)
    (observed-temp-c int)
    (notes           (string-ascii 128))
  ) ...)
```

Records a temperature excursion event for an active, temperature-controlled shipment. The shipment must not be Delivered or Rejected. Only certified handlers may call this function. Returns the excursion index as `(ok uint)`.

| Parameter | Type | Description |
|---|---|---|
| shipment-id | uint | ID of the affected shipment |
| observed-temp-c | int | Observed temperature in degrees Celsius |
| notes | string-ascii 128 | Contextual notes about the excursion |

---

### Recall Management

---

#### `issue-recall`

```clarity
(define-public (issue-recall
    (batch-id uint)
    (reason   (string-ascii 256))
    (scope    (string-ascii 128))
  ) ...)
```

Issues a recall against a batch, recording the reason and scope on-chain. A batch may only be recalled once. Requires admin or owner. Scope values are free-form but conventionally use `"full"`, `"partial"`, `"voluntary"`, or `"regulatory"`.

| Parameter | Type | Description |
|---|---|---|
| batch-id | uint | ID of the batch to recall |
| reason | string-ascii 256 | Description of the reason for the recall |
| scope | string-ascii 128 | Scope of the recall |

Returns `(ok true)` on success.

---

#### `recall-shipment`

```clarity
(define-public (recall-shipment (shipment-id uint)) ...)
```

Force-recalls a specific shipment that has not yet been delivered. Sets the shipment status to Recalled and records the closed block height. Requires admin or owner.

| Parameter | Type | Description |
|---|---|---|
| shipment-id | uint | ID of the shipment to recall |

Returns `(ok true)` on success.

---

### Incident Reporting

---

#### `report-incident`

```clarity
(define-public (report-incident
    (reagent-id    uint)
    (batch-id      (optional uint))
    (shipment-id   (optional uint))
    (incident-type (string-ascii 32))
    (severity      uint)
    (description   (string-ascii 256))
  ) ...)
```

Files a safety or hazard incident report linked to a reagent, and optionally to a batch and/or shipment. Any principal may report an incident. Returns the new `incident-id` as `(ok uint)`.

| Parameter | Type | Description |
|---|---|---|
| reagent-id | uint | ID of the reagent involved |
| batch-id | optional uint | ID of the involved batch, if applicable |
| shipment-id | optional uint | ID of the involved shipment, if applicable |
| incident-type | string-ascii 32 | Type of incident, e.g. `"spill"`, `"exposure"`, `"fire"`, `"improper-storage"` |
| severity | uint | Severity level: 1 = low, 2 = medium, 3 = high, 4 = critical |
| description | string-ascii 256 | Description of the incident |

---

#### `resolve-incident`

```clarity
(define-public (resolve-incident (incident-id uint)) ...)
```

Marks an open incident as resolved and records the resolution block height. Requires admin or owner.

| Parameter | Type | Description |
|---|---|---|
| incident-id | uint | ID of the incident to resolve |

Returns `(ok true)` on success.

---

### Read-Only Queries

| Function | Parameters | Returns | Description |
|---|---|---|---|
| `get-reagent` | `reagent-id uint` | `(optional reagent)` | Full hazard profile for a reagent by ID |
| `get-reagent-by-cas` | `cas-number string-ascii 16` | `(optional reagent)` | Full hazard profile by CAS number |
| `get-batch` | `batch-id uint` | `(optional batch)` | Batch record by ID |
| `get-batch-by-lot` | `lot-number string-ascii 32` | `(optional batch)` | Batch record by lot number |
| `get-shipment` | `shipment-id uint` | `(optional shipment)` | Shipment record by ID |
| `get-temp-excursion` | `shipment-id uint`, `excursion-index uint` | `(optional excursion)` | Individual temperature excursion record |
| `get-excursion-count` | `shipment-id uint` | `{ count: uint }` | Total number of excursions logged for a shipment |
| `get-recall` | `batch-id uint` | `(optional recall)` | Recall record for a batch |
| `get-incident` | `incident-id uint` | `(optional incident)` | Incident record by ID |
| `get-reagent-count` | none | `uint` | Total number of registered reagents |
| `get-batch-count` | none | `uint` | Total number of recorded batches |
| `get-shipment-count` | none | `uint` | Total number of initiated shipments |
| `get-incident-count` | none | `uint` | Total number of filed incidents |
| `is-batch-recalled` | `batch-id uint` | `bool` | Whether a batch has an active recall |
| `is-batch-expired` | `batch-id uint` | `bool` | Whether a batch has passed its expiry block |
| `check-role` | `who principal` | `{ is-admin, is-certifier, is-certified-handler }` | Returns the role flags for any principal |
| `batch-purity-basis-points` | `batch-id uint` | `(optional uint)` | Batch purity expressed in basis points (ppm / 10) |
| `get-compliance-summary` | `batch-id uint` | `(optional summary)` | Combined reagent, batch, recall, and expiry snapshot |

---

## Role System

The contract enforces a four-tier role hierarchy:

| Role | Assigned By | Capabilities |
|---|---|---|
| Contract Owner | Set at deployment (`tx-sender`) | All admin actions; add/remove admins; remove admins |
| Admin | Contract owner or existing admin | Register reagents, update safety data, issue recalls, resolve incidents, manage certifiers and handlers |
| Certifier | Admin or contract owner | Certify (approve or reject) batches |
| Certified Handler | Admin or contract owner | Dispense from batches, initiate shipments, log temperature excursions |

Any principal may report incidents. All other write operations require a specific role.

---

## Constants and Enumerations

### GHS Hazard Classes

| Value | Class |
|---|---|
| 1 | Explosive |
| 2 | Flammable Gas |
| 3 | Flammable Liquid |
| 4 | Flammable Solid |
| 5 | Oxidizer |
| 6 | Toxic |
| 7 | Radioactive |
| 8 | Corrosive |
| 9 | Miscellaneous |

### Shipment Status Codes

| Value | Status | Description |
|---|---|---|
| 0 | Pending | Shipment initiated, not yet picked up |
| 1 | In-Transit | Carrier has confirmed pickup |
| 2 | Delivered | Recipient has confirmed delivery |
| 3 | Rejected | Recipient has rejected the shipment |
| 4 | Recalled | Shipment force-recalled by an administrator |

### Purity Encoding

Purity and water content are stored as parts-per-million where `1000000` represents 100.000000% purity. The helper `batch-purity-basis-points` converts ppm to basis points by dividing by 10, so `999500 ppm` returns `99950 bp` representing 99.950%.

### Block Height as Timestamps

All temporal data uses `stacks-block-height` rather than wall-clock time. Expiry blocks must be calculated by the caller based on the expected block production rate.

---

## Error Codes

| Constant | Code | Condition |
|---|---|---|
| ERR-NOT-AUTHORIZED | u100 | Caller does not have the required role |
| ERR-ALREADY-REGISTERED | u101 | CAS number is already registered |
| ERR-REAGENT-NOT-FOUND | u102 | No reagent exists for the given ID or CAS number |
| ERR-BATCH-NOT-FOUND | u103 | No batch exists for the given ID or lot number |
| ERR-SHIPMENT-NOT-FOUND | u104 | No shipment exists for the given ID |
| ERR-INVALID-PURITY | u105 | Purity value exceeds 1,000,000 ppm |
| ERR-INVALID-HAZARD-CLASS | u106 | Hazard class is outside the 1–9 range |
| ERR-BATCH-ALREADY-EXISTS | u107 | Lot number is already registered |
| ERR-SHIPMENT-ALREADY-EXISTS | u108 | Reserved for future use |
| ERR-INVALID-STATUS | u109 | Status transition is not permitted in the current state |
| ERR-CERTIFIER-NOT-FOUND | u110 | Caller is not a registered certifier |
| ERR-ALREADY-CERTIFIED | u111 | Batch has already been certified |
| ERR-BATCH-NOT-APPROVED | u112 | Operation requires an approved batch |
| ERR-SHIPMENT-CLOSED | u113 | Shipment is already in a terminal state |
| ERR-INVALID-TEMP-RANGE | u114 | Minimum temperature is not less than maximum temperature |
| ERR-HANDLER-NOT-FOUND | u115 | Principal is not a registered certified handler |
| ERR-INVALID-STRING | u116 | Reserved for string validation |

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v2.0.0 or later
- [Node.js](https://nodejs.org/) v18 or later (for Clarinet JS SDK tests)
- [Git](https://git-scm.com/)

### Install Clarinet

**macOS (Homebrew)**

```bash
brew install clarinet
```

**Linux / Windows (via installer script)**

```bash
curl -L https://github.com/hirosystems/clarinet/releases/latest/download/clarinet-linux-x64.tar.gz | tar -xz
sudo mv clarinet /usr/local/bin
```

Verify the installation:

```bash
clarinet --version
```

### Clone the Repository

```bash
git clone https://github.com/your-org/reagent.git
cd reagent
```

### Initialize a Clarinet Project

If starting from scratch, initialize a new Clarinet project and add the contract:

```bash
clarinet new reagent
cd reagent
clarinet contract new reagent
```

Copy the contract source into `contracts/reagent.clar`.

### Verify the Contract

```bash
clarinet check
```

This performs syntax and type checking on all contracts in the project. A successful run produces no errors.

### Run Tests

```bash
clarinet test
```

---

## Deployment

### Local Development (Clarinet Console)

Start an interactive REPL with a local simulated chain:

```bash
clarinet console
```

Inside the console, deploy and interact with the contract directly:

```clarity
;; Check contract deployment
(contract-call? .reagent get-reagent-count)
```

### Testnet Deployment

1. Ensure your `Clarinet.toml` is configured with the correct contract paths.

2. Generate or import a Stacks wallet for the deploying account:

```bash
stx make_keychain
```

3. Fund the testnet address using the [Stacks testnet faucet](https://explorer.hiro.so/sandbox/faucet?chain=testnet).

4. Deploy using the Stacks CLI or Clarinet deployments:

```bash
clarinet deployments generate --testnet --low-cost
clarinet deployments apply -p deployments/default.testnet-plan.yaml
```

5. Confirm deployment by querying the contract on the [Stacks Explorer](https://explorer.hiro.so/?chain=testnet).

### Mainnet Deployment

1. Audit the contract thoroughly before mainnet deployment.

2. Ensure the deploying wallet holds sufficient STX to cover deployment fees.

3. Generate a mainnet deployment plan:

```bash
clarinet deployments generate --mainnet
```

4. Review the generated plan in `deployments/default.mainnet-plan.yaml`, then apply:

```bash
clarinet deployments apply -p deployments/default.mainnet-plan.yaml
```

The deploying `tx-sender` becomes the `CONTRACT-OWNER` and holds the highest privilege level.

---

## Usage Examples

The following examples use the Clarinet console syntax. Replace `.reagent` with the fully qualified contract principal after deployment.

### Register a Reagent

```clarity
(contract-call? .reagent register-reagent
  "Sulfuric Acid"          ;; name
  "7664-93-9"              ;; CAS number
  u8                       ;; hazard-class: Corrosive
  (list u6)                ;; secondary-hazards: Toxic
  i38                      ;; flash-point-c (not applicable, set high)
  i10                      ;; min-storage-c
  i40                      ;; max-storage-c
  false                    ;; requires-inert-atmosphere
  false                    ;; requires-refrigeration
  "Acid-resistant gloves, face shield, lab coat"
  "Flush with water for 15 minutes. Seek medical attention."
  "UN1830"                 ;; UN transport number
)
```

### Record a Batch

```clarity
(contract-call? .reagent record-batch
  u1                       ;; reagent-id
  "LOT-2026-001"           ;; lot-number
  u200000                  ;; expiry-block (future block height)
  u980000                  ;; purity-ppm: 98.0000%
  u500                     ;; water-content-ppm: 0.0500%
  "Titration"              ;; assay-method
  u5000                    ;; quantity-kg: 5000 units
  "Warehouse A, Shelf 3"   ;; storage-location
  "Standard production run"
)
```

### Certify a Batch

```clarity
;; Called by a principal with the certifier role
(contract-call? .reagent certify-batch u1 true)
```

### Initiate a Shipment

```clarity
;; Called by a principal with the certified-handler role
(contract-call? .reagent initiate-shipment
  u1                                   ;; batch-id
  'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7  ;; carrier principal
  'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE  ;; recipient principal
  "Frankfurt Chemical Park"            ;; origin
  "Rotterdam Distribution Centre"      ;; destination
  u500                                 ;; quantity-kg
  u8                                   ;; transport-class: Corrosive
  true                                 ;; adr-compliant
  false                                ;; temp-controlled
  i0                                   ;; min-temp-c (ignored)
  i0                                   ;; max-temp-c (ignored)
  "TRK-2026-00421"                     ;; tracking-ref
)
```

### Query Compliance Summary

```clarity
(contract-call? .reagent get-compliance-summary u1)
```

Returns a map containing lot number, reagent name, CAS number, UN number, hazard class, purity, approval status, recall status, expiry status, and PPE requirements.

---

## Security Considerations

**Role Separation**: The contract owner, admins, certifiers, and certified handlers are distinct roles. No single role has unrestricted access to all operations. The contract owner is the only principal that can remove admins, preventing admin privilege escalation.

**Immutable Audit Trail**: All data written to the chain is permanent. Deactivating a reagent or recalling a batch does not delete historical records — it sets a status flag, preserving a complete audit trail.

**One-Time Certification**: A batch can only be certified once. This prevents a certifier from reversing a rejection or a second certifier from overriding the first decision.

**CAS Number Uniqueness**: The `reagent-by-cas` map enforces global uniqueness of CAS numbers, preventing duplicate registrations of the same chemical under different IDs.

**Quantity Guard**: Both `dispense-from-batch` and `initiate-shipment` verify that the requested quantity does not exceed `quantity-remaining-kg`, preventing over-allocation.

**Temperature Range Validation**: The `valid-temp-range` check enforces that the minimum temperature is strictly less than the maximum, preventing logically inconsistent range declarations.

**Contract Owner Immutability**: `CONTRACT-OWNER` is set to `tx-sender` at deployment time and is a compile-time constant. It cannot be transferred after deployment. Plan the deploying address accordingly.