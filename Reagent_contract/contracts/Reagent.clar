;; title: Reagent
;; version: 1.0.0
;; summary: Chemical product safety and handling verification
;; description: Hazard profiles, batch purity, and transport compliance on one ledger

;; ============================================================
;; CONSTANTS
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED          (err u100))
(define-constant ERR-ALREADY-REGISTERED      (err u101))
(define-constant ERR-REAGENT-NOT-FOUND       (err u102))
(define-constant ERR-BATCH-NOT-FOUND         (err u103))
(define-constant ERR-SHIPMENT-NOT-FOUND      (err u104))
(define-constant ERR-INVALID-PURITY          (err u105))
(define-constant ERR-INVALID-HAZARD-CLASS    (err u106))
(define-constant ERR-BATCH-ALREADY-EXISTS    (err u107))
(define-constant ERR-SHIPMENT-ALREADY-EXISTS (err u108))
(define-constant ERR-INVALID-STATUS          (err u109))
(define-constant ERR-CERTIFIER-NOT-FOUND     (err u110))
(define-constant ERR-ALREADY-CERTIFIED       (err u111))
(define-constant ERR-BATCH-NOT-APPROVED      (err u112))
(define-constant ERR-SHIPMENT-CLOSED         (err u113))
(define-constant ERR-INVALID-TEMP-RANGE      (err u114))
(define-constant ERR-HANDLER-NOT-FOUND       (err u115))
(define-constant ERR-INVALID-STRING          (err u116))

;; Hazard classes (GHS/UN classification)
;; 1=Explosive 2=Flammable-Gas 3=Flammable-Liquid 4=Flammable-Solid
;; 5=Oxidizer 6=Toxic 7=Radioactive 8=Corrosive 9=Miscellaneous
(define-constant HAZARD-CLASS-MIN u1)
(define-constant HAZARD-CLASS-MAX u9)

;; Purity expressed as parts-per-million (0-1000000 = 0.000000% to 100.000000%)
(define-constant PURITY-MAX u1000000)

;; Shipment status codes
(define-constant STATUS-PENDING    u0)
(define-constant STATUS-IN-TRANSIT u1)
(define-constant STATUS-DELIVERED  u2)
(define-constant STATUS-REJECTED   u3)
(define-constant STATUS-RECALLED   u4)

;; ============================================================
;; DATA VARS
;; ============================================================

(define-data-var reagent-count  uint u0)
(define-data-var batch-count    uint u0)
(define-data-var shipment-count uint u0)
(define-data-var incident-count uint u0)

;; ============================================================
;; DATA MAPS
;; ============================================================

;; Authorized roles
(define-map admins             principal bool)
(define-map certifiers         principal bool)   ;; can approve batches
(define-map certified-handlers principal bool)   ;; licensed handlers/carriers

;; Reagent registry - core chemical identity and hazard profile
(define-map reagents
  { reagent-id: uint }
  {
    name:                      (string-ascii 64),
    cas-number:                (string-ascii 16),   ;; CAS registry number e.g. "7664-93-9"
    manufacturer:              principal,
    hazard-class:              uint,                ;; primary GHS hazard class 1-9
    secondary-hazards:         (list 4 uint),       ;; up to 4 secondary hazard classes
    flash-point-c:             int,                 ;; flash point in Celsius (signed for sub-zero)
    min-storage-c:             int,                 ;; minimum storage temp Celsius
    max-storage-c:             int,                 ;; maximum storage temp Celsius
    requires-inert-atmosphere: bool,
    requires-refrigeration:    bool,
    ppe-required:              (string-ascii 128),  ;; personal protective equipment notes
    first-aid-notes:           (string-ascii 256),
    un-number:                 (string-ascii 8),    ;; UN transport number e.g. "UN1830"
    registered-at:             uint,                ;; stacks-block-height at registration
    active:                    bool
  }
)

;; Reagent lookup by CAS number
(define-map reagent-by-cas
  { cas-number: (string-ascii 16) }
  { reagent-id: uint }
)

;; Batch records - purity and provenance for each production lot
(define-map batches
  { batch-id: uint }
  {
    reagent-id:            uint,
    lot-number:            (string-ascii 32),
    manufacturer:          principal,
    production-block:      uint,              ;; stacks-block-height of production entry
    expiry-block:          uint,              ;; stacks-block-height representing expiry
    purity-ppm:            uint,              ;; measured purity in parts-per-million
    water-content-ppm:     uint,              ;; water content in ppm
    assay-method:          (string-ascii 64), ;; e.g. "HPLC", "GC-MS", "Titration"
    certifier:             (optional principal),
    certified-at:          (optional uint),
    approved:              bool,
    quantity-kg:           uint,              ;; total quantity (grams for precision)
    quantity-remaining-kg: uint,
    storage-location:      (string-ascii 64),
    notes:                 (string-ascii 256)
  }
)

;; Batch lookup by lot number
(define-map batch-by-lot
  { lot-number: (string-ascii 32) }
  { batch-id: uint }
)

;; Shipment / transport compliance records
(define-map shipments
  { shipment-id: uint }
  {
    batch-id:         uint,
    shipper:          principal,
    carrier:          principal,
    recipient:        principal,
    origin:           (string-ascii 64),
    destination:      (string-ascii 64),
    quantity-kg:      uint,             ;; quantity shipped (grams for precision)
    status:           uint,             ;; see STATUS-* constants
    transport-class:  uint,             ;; UN transport hazard class verified
    adr-compliant:    bool,             ;; ADR/DOT dangerous goods compliance flag
    temp-controlled:  bool,
    min-temp-c:       int,
    max-temp-c:       int,
    initiated-at:     uint,             ;; stacks-block-height
    in-transit-at:    (optional uint),
    delivered-at:     (optional uint),
    closed-at:        (optional uint),
    rejection-reason: (string-ascii 128),
    tracking-ref:     (string-ascii 64)
  }
)

;; Temperature excursion log for cold-chain shipments
(define-map temp-excursions
  { shipment-id: uint, excursion-index: uint }
  {
    recorded-by:     principal,
    recorded-at:     uint,    ;; stacks-block-height
    observed-temp-c: int,
    notes:           (string-ascii 128)
  }
)

(define-map shipment-excursion-count
  { shipment-id: uint }
  { count: uint }
)

;; Incident / hazard event log
(define-map incidents
  { incident-id: uint }
  {
    reagent-id:    uint,
    batch-id:      (optional uint),
    shipment-id:   (optional uint),
    reporter:      principal,
    incident-type: (string-ascii 32),   ;; "spill","exposure","fire","improper-storage"
    severity:      uint,                ;; 1=low 2=medium 3=high 4=critical
    description:   (string-ascii 256),
    reported-at:   uint,
    resolved:      bool,
    resolved-at:   (optional uint)
  }
)

;; Recall registry
(define-map recalls
  { batch-id: uint }
  {
    recalled-by: principal,
    reason:      (string-ascii 256),
    recalled-at: uint,
    scope:       (string-ascii 128)   ;; "full","partial","voluntary","regulatory"
  }
)

;; ============================================================
;; PRIVATE HELPERS
;; ============================================================

(define-private (is-admin (who principal))
  (default-to false (map-get? admins who))
)

(define-private (is-certifier (who principal))
  (default-to false (map-get? certifiers who))
)

(define-private (is-certified-handler (who principal))
  (default-to false (map-get? certified-handlers who))
)

(define-private (is-admin-or-owner (who principal))
  (or (is-eq who CONTRACT-OWNER) (is-admin who))
)

(define-private (valid-hazard-class (class uint))
  (and (>= class HAZARD-CLASS-MIN) (<= class HAZARD-CLASS-MAX))
)

(define-private (valid-purity (ppm uint))
  (<= ppm PURITY-MAX)
)

(define-private (valid-temp-range (lo int) (hi int))
  (< lo hi)
)

;; ============================================================
;; ADMIN MANAGEMENT
;; ============================================================

(define-public (add-admin (new-admin principal))
  (begin
    (asserts! (is-admin-or-owner tx-sender) ERR-NOT-AUTHORIZED)
    (map-set admins new-admin true)
    (ok true)
  )
)

(define-public (remove-admin (target principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (map-delete admins target)
    (ok true)
  )
)

(define-public (add-certifier (new-certifier principal))
  (begin
    (asserts! (is-admin-or-owner tx-sender) ERR-NOT-AUTHORIZED)
    (map-set certifiers new-certifier true)
    (ok true)
  )
)

(define-public (remove-certifier (target principal))
  (begin
    (asserts! (is-admin-or-owner tx-sender) ERR-NOT-AUTHORIZED)
    (map-delete certifiers target)
    (ok true)
  )
)

(define-public (add-certified-handler (handler principal))
  (begin
    (asserts! (is-admin-or-owner tx-sender) ERR-NOT-AUTHORIZED)
    (map-set certified-handlers handler true)
    (ok true)
  )
)

(define-public (remove-certified-handler (handler principal))
  (begin
    (asserts! (is-admin-or-owner tx-sender) ERR-NOT-AUTHORIZED)
    (map-delete certified-handlers handler)
    (ok true)
  )
)

;; ============================================================
;; REAGENT REGISTRY
;; ============================================================

;; Register a new chemical reagent with full hazard profile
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
  )
  (let
    (
      (next-id (+ (var-get reagent-count) u1))
    )
    (asserts! (is-admin-or-owner tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (valid-hazard-class hazard-class) ERR-INVALID-HAZARD-CLASS)
    (asserts! (valid-temp-range min-storage-c max-storage-c) ERR-INVALID-TEMP-RANGE)
    (asserts! (is-none (map-get? reagent-by-cas { cas-number: cas-number }))
              ERR-ALREADY-REGISTERED)
    (map-set reagents
      { reagent-id: next-id }
      {
        name:                      name,
        cas-number:                cas-number,
        manufacturer:              tx-sender,
        hazard-class:              hazard-class,
        secondary-hazards:         secondary-hazards,
        flash-point-c:             flash-point-c,
        min-storage-c:             min-storage-c,
        max-storage-c:             max-storage-c,
        requires-inert-atmosphere: requires-inert-atmosphere,
        requires-refrigeration:    requires-refrigeration,
        ppe-required:              ppe-required,
        first-aid-notes:           first-aid-notes,
        un-number:                 un-number,
        registered-at:             stacks-block-height,
        active:                    true
      }
    )
    (map-set reagent-by-cas { cas-number: cas-number } { reagent-id: next-id })
    (var-set reagent-count next-id)
    (ok next-id)
  )
)

;; Update safety information on an existing reagent
(define-public (update-reagent-safety
    (reagent-id      uint)
    (ppe-required    (string-ascii 128))
    (first-aid-notes (string-ascii 256))
    (min-storage-c   int)
    (max-storage-c   int)
  )
  (let
    (
      (reagent (unwrap! (map-get? reagents { reagent-id: reagent-id })
                        ERR-REAGENT-NOT-FOUND))
    )
    (asserts! (is-admin-or-owner tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (valid-temp-range min-storage-c max-storage-c) ERR-INVALID-TEMP-RANGE)
    (map-set reagents
      { reagent-id: reagent-id }
      (merge reagent {
        ppe-required:    ppe-required,
        first-aid-notes: first-aid-notes,
        min-storage-c:   min-storage-c,
        max-storage-c:   max-storage-c
      })
    )
    (ok true)
  )
)

;; Deactivate a reagent (soft delete - full history preserved)
(define-public (deactivate-reagent (reagent-id uint))
  (let
    (
      (reagent (unwrap! (map-get? reagents { reagent-id: reagent-id })
                        ERR-REAGENT-NOT-FOUND))
    )
    (asserts! (is-admin-or-owner tx-sender) ERR-NOT-AUTHORIZED)
    (map-set reagents
      { reagent-id: reagent-id }
      (merge reagent { active: false })
    )
    (ok true)
  )
)

;; ============================================================
;; BATCH MANAGEMENT
;; ============================================================

;; Record a new production batch with purity assay results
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
  )
  (let
    (
      (next-id (+ (var-get batch-count) u1))
    )
    (asserts! (is-some (map-get? reagents { reagent-id: reagent-id }))
              ERR-REAGENT-NOT-FOUND)
    (asserts! (is-none (map-get? batch-by-lot { lot-number: lot-number }))
              ERR-BATCH-ALREADY-EXISTS)
    (asserts! (valid-purity purity-ppm) ERR-INVALID-PURITY)
    (asserts! (valid-purity water-content-ppm) ERR-INVALID-PURITY)
    (asserts! (> expiry-block stacks-block-height) ERR-INVALID-STATUS)
    (map-set batches
      { batch-id: next-id }
      {
        reagent-id:            reagent-id,
        lot-number:            lot-number,
        manufacturer:          tx-sender,
        production-block:      stacks-block-height,
        expiry-block:          expiry-block,
        purity-ppm:            purity-ppm,
        water-content-ppm:     water-content-ppm,
        assay-method:          assay-method,
        certifier:             none,
        certified-at:          none,
        approved:              false,
        quantity-kg:           quantity-kg,
        quantity-remaining-kg: quantity-kg,
        storage-location:      storage-location,
        notes:                 notes
      }
    )
    (map-set batch-by-lot { lot-number: lot-number } { batch-id: next-id })
    (var-set batch-count next-id)
    (ok next-id)
  )
)

;; Certifier approves or rejects a batch after independent verification
(define-public (certify-batch (batch-id uint) (approve bool))
  (let
    (
      (batch (unwrap! (map-get? batches { batch-id: batch-id })
                      ERR-BATCH-NOT-FOUND))
    )
    (asserts! (is-certifier tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (get certifier batch)) ERR-ALREADY-CERTIFIED)
    (map-set batches
      { batch-id: batch-id }
      (merge batch {
        certifier:    (some tx-sender),
        certified-at: (some stacks-block-height),
        approved:     approve
      })
    )
    (ok true)
  )
)

;; Update remaining quantity after dispensing from a certified batch
(define-public (dispense-from-batch (batch-id uint) (quantity-kg uint))
  (let
    (
      (batch (unwrap! (map-get? batches { batch-id: batch-id })
                      ERR-BATCH-NOT-FOUND))
    )
    (asserts! (is-certified-handler tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get approved batch) ERR-BATCH-NOT-APPROVED)
    (asserts! (>= (get quantity-remaining-kg batch) quantity-kg) ERR-INVALID-STATUS)
    (map-set batches
      { batch-id: batch-id }
      (merge batch {
        quantity-remaining-kg: (- (get quantity-remaining-kg batch) quantity-kg)
      })
    )
    (ok true)
  )
)

;; ============================================================
;; SHIPMENT / TRANSPORT COMPLIANCE
;; ============================================================

;; Initiate a new hazardous-goods shipment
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
  )
  (let
    (
      (next-id (+ (var-get shipment-count) u1))
      (batch   (unwrap! (map-get? batches { batch-id: batch-id })
                        ERR-BATCH-NOT-FOUND))
    )
    (asserts! (is-certified-handler tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (get approved batch) ERR-BATCH-NOT-APPROVED)
    (asserts! (is-certified-handler carrier) ERR-HANDLER-NOT-FOUND)
    (asserts! (valid-hazard-class transport-class) ERR-INVALID-HAZARD-CLASS)
    (asserts! (>= (get quantity-remaining-kg batch) quantity-kg) ERR-INVALID-STATUS)
    (asserts! (or (not temp-controlled) (valid-temp-range min-temp-c max-temp-c))
              ERR-INVALID-TEMP-RANGE)
    (map-set shipments
      { shipment-id: next-id }
      {
        batch-id:         batch-id,
        shipper:          tx-sender,
        carrier:          carrier,
        recipient:        recipient,
        origin:           origin,
        destination:      destination,
        quantity-kg:      quantity-kg,
        status:           STATUS-PENDING,
        transport-class:  transport-class,
        adr-compliant:    adr-compliant,
        temp-controlled:  temp-controlled,
        min-temp-c:       min-temp-c,
        max-temp-c:       max-temp-c,
        initiated-at:     stacks-block-height,
        in-transit-at:    none,
        delivered-at:     none,
        closed-at:        none,
        rejection-reason: "",
        tracking-ref:     tracking-ref
      }
    )
    (map-set shipment-excursion-count { shipment-id: next-id } { count: u0 })
    (var-set shipment-count next-id)
    (ok next-id)
  )
)

;; Carrier marks shipment as picked up / in transit
(define-public (mark-in-transit (shipment-id uint))
  (let
    (
      (shipment (unwrap! (map-get? shipments { shipment-id: shipment-id })
                         ERR-SHIPMENT-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get carrier shipment)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status shipment) STATUS-PENDING) ERR-INVALID-STATUS)
    (map-set shipments
      { shipment-id: shipment-id }
      (merge shipment {
        status:        STATUS-IN-TRANSIT,
        in-transit-at: (some stacks-block-height)
      })
    )
    (ok true)
  )
)

;; Recipient confirms successful delivery
(define-public (confirm-delivery (shipment-id uint))
  (let
    (
      (shipment (unwrap! (map-get? shipments { shipment-id: shipment-id })
                         ERR-SHIPMENT-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get recipient shipment)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status shipment) STATUS-IN-TRANSIT) ERR-INVALID-STATUS)
    (map-set shipments
      { shipment-id: shipment-id }
      (merge shipment {
        status:       STATUS-DELIVERED,
        delivered-at: (some stacks-block-height),
        closed-at:    (some stacks-block-height)
      })
    )
    (ok true)
  )
)

;; Recipient rejects shipment (e.g. damaged, wrong temp, missing documentation)
(define-public (reject-shipment
    (shipment-id uint)
    (reason      (string-ascii 128))
  )
  (let
    (
      (shipment (unwrap! (map-get? shipments { shipment-id: shipment-id })
                         ERR-SHIPMENT-NOT-FOUND))
    )
    (asserts! (is-eq tx-sender (get recipient shipment)) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status shipment) STATUS-IN-TRANSIT) ERR-INVALID-STATUS)
    (map-set shipments
      { shipment-id: shipment-id }
      (merge shipment {
        status:           STATUS-REJECTED,
        rejection-reason: reason,
        closed-at:        (some stacks-block-height)
      })
    )
    (ok true)
  )
)

;; Log a temperature excursion event during cold-chain transport
(define-public (log-temp-excursion
    (shipment-id     uint)
    (observed-temp-c int)
    (notes           (string-ascii 128))
  )
  (let
    (
      (shipment   (unwrap! (map-get? shipments { shipment-id: shipment-id })
                           ERR-SHIPMENT-NOT-FOUND))
      (exc-data   (default-to { count: u0 }
                    (map-get? shipment-excursion-count { shipment-id: shipment-id })))
      (next-index (get count exc-data))
    )
    (asserts! (is-certified-handler tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (not (is-eq (get status shipment) STATUS-DELIVERED)) ERR-SHIPMENT-CLOSED)
    (asserts! (not (is-eq (get status shipment) STATUS-REJECTED))  ERR-SHIPMENT-CLOSED)
    (asserts! (get temp-controlled shipment) ERR-INVALID-STATUS)
    (map-set temp-excursions
      { shipment-id: shipment-id, excursion-index: next-index }
      {
        recorded-by:     tx-sender,
        recorded-at:     stacks-block-height,
        observed-temp-c: observed-temp-c,
        notes:           notes
      }
    )
    (map-set shipment-excursion-count
      { shipment-id: shipment-id }
      { count: (+ next-index u1) }
    )
    (ok next-index)
  )
)

;; ============================================================
;; RECALL MANAGEMENT
;; ============================================================

;; Issue a batch recall (regulatory or voluntary)
(define-public (issue-recall
    (batch-id uint)
    (reason   (string-ascii 256))
    (scope    (string-ascii 128))
  )
  (let
    (
      (batch (unwrap! (map-get? batches { batch-id: batch-id })
                      ERR-BATCH-NOT-FOUND))
    )
    (asserts! (is-admin-or-owner tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-none (map-get? recalls { batch-id: batch-id })) ERR-ALREADY-CERTIFIED)
    (map-set recalls
      { batch-id: batch-id }
      {
        recalled-by: tx-sender,
        reason:      reason,
        recalled-at: stacks-block-height,
        scope:       scope
      }
    )
    (ok true)
  )
)

;; Admin force-recalls a specific in-flight shipment
(define-public (recall-shipment (shipment-id uint))
  (let
    (
      (shipment (unwrap! (map-get? shipments { shipment-id: shipment-id })
                         ERR-SHIPMENT-NOT-FOUND))
    )
    (asserts! (is-admin-or-owner tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (not (is-eq (get status shipment) STATUS-DELIVERED)) ERR-SHIPMENT-CLOSED)
    (asserts! (not (is-eq (get status shipment) STATUS-RECALLED))  ERR-INVALID-STATUS)
    (map-set shipments
      { shipment-id: shipment-id }
      (merge shipment {
        status:    STATUS-RECALLED,
        closed-at: (some stacks-block-height)
      })
    )
    (ok true)
  )
)

;; ============================================================
;; INCIDENT REPORTING
;; ============================================================

(define-public (report-incident
    (reagent-id    uint)
    (batch-id      (optional uint))
    (shipment-id   (optional uint))
    (incident-type (string-ascii 32))
    (severity      uint)
    (description   (string-ascii 256))
  )
  (let
    (
      (next-id (+ (var-get incident-count) u1))
    )
    (asserts! (is-some (map-get? reagents { reagent-id: reagent-id }))
              ERR-REAGENT-NOT-FOUND)
    (asserts! (and (>= severity u1) (<= severity u4)) ERR-INVALID-STATUS)
    (map-set incidents
      { incident-id: next-id }
      {
        reagent-id:    reagent-id,
        batch-id:      batch-id,
        shipment-id:   shipment-id,
        reporter:      tx-sender,
        incident-type: incident-type,
        severity:      severity,
        description:   description,
        reported-at:   stacks-block-height,
        resolved:      false,
        resolved-at:   none
      }
    )
    (var-set incident-count next-id)
    (ok next-id)
  )
)

(define-public (resolve-incident (incident-id uint))
  (let
    (
      (incident (unwrap! (map-get? incidents { incident-id: incident-id })
                         ERR-BATCH-NOT-FOUND))
    )
    (asserts! (is-admin-or-owner tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (not (get resolved incident)) ERR-INVALID-STATUS)
    (map-set incidents
      { incident-id: incident-id }
      (merge incident {
        resolved:    true,
        resolved-at: (some stacks-block-height)
      })
    )
    (ok true)
  )
)

;; ============================================================
;; READ-ONLY QUERIES
;; ============================================================

(define-read-only (get-reagent (reagent-id uint))
  (map-get? reagents { reagent-id: reagent-id })
)

(define-read-only (get-reagent-by-cas (cas-number (string-ascii 16)))
  (match (map-get? reagent-by-cas { cas-number: cas-number })
    entry (map-get? reagents { reagent-id: (get reagent-id entry) })
    none
  )
)

(define-read-only (get-batch (batch-id uint))
  (map-get? batches { batch-id: batch-id })
)

(define-read-only (get-batch-by-lot (lot-number (string-ascii 32)))
  (match (map-get? batch-by-lot { lot-number: lot-number })
    entry (map-get? batches { batch-id: (get batch-id entry) })
    none
  )
)

(define-read-only (get-shipment (shipment-id uint))
  (map-get? shipments { shipment-id: shipment-id })
)

(define-read-only (get-temp-excursion
    (shipment-id     uint)
    (excursion-index uint)
  )
  (map-get? temp-excursions
    { shipment-id: shipment-id, excursion-index: excursion-index })
)

(define-read-only (get-excursion-count (shipment-id uint))
  (default-to { count: u0 }
    (map-get? shipment-excursion-count { shipment-id: shipment-id }))
)

(define-read-only (get-recall (batch-id uint))
  (map-get? recalls { batch-id: batch-id })
)

(define-read-only (get-incident (incident-id uint))
  (map-get? incidents { incident-id: incident-id })
)

(define-read-only (get-reagent-count)
  (var-get reagent-count)
)

(define-read-only (get-batch-count)
  (var-get batch-count)
)

(define-read-only (get-shipment-count)
  (var-get shipment-count)
)

(define-read-only (get-incident-count)
  (var-get incident-count)
)

(define-read-only (is-batch-recalled (batch-id uint))
  (is-some (map-get? recalls { batch-id: batch-id }))
)

(define-read-only (is-batch-expired (batch-id uint))
  (match (map-get? batches { batch-id: batch-id })
    batch (>= stacks-block-height (get expiry-block batch))
    false
  )
)

(define-read-only (check-role (who principal))
  {
    is-admin:             (is-admin who),
    is-certifier:         (is-certifier who),
    is-certified-handler: (is-certified-handler who)
  }
)

;; Returns purity in basis points (purity-ppm / 10)
;; Example: 999500 ppm -> 99950 basis points -> 99.950%
(define-read-only (batch-purity-basis-points (batch-id uint))
  (match (map-get? batches { batch-id: batch-id })
    batch (some (/ (get purity-ppm batch) u10))
    none
  )
)

;; Combined compliance summary - reagent + batch + recall/expiry in one call
(define-read-only (get-compliance-summary (batch-id uint))
  (match (map-get? batches { batch-id: batch-id })
    batch
      (match (map-get? reagents { reagent-id: (get reagent-id batch) })
        reagent
          (some {
            lot-number:    (get lot-number batch),
            reagent-name:  (get name reagent),
            cas-number:    (get cas-number reagent),
            un-number:     (get un-number reagent),
            hazard-class:  (get hazard-class reagent),
            purity-ppm:    (get purity-ppm batch),
            approved:      (get approved batch),
            recalled:      (is-some (map-get? recalls { batch-id: batch-id })),
            expired:       (>= stacks-block-height (get expiry-block batch)),
            ppe-required:  (get ppe-required reagent)
          })
        none
      )
    none
  )
)
