;; NGO Transparency Platform - Blockchain-Backed Data Reporting Tool
;; Enables NGOs to maintain transparent, immutable records of operations and donor contributions

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-already-initialized (err u102))
(define-constant err-not-initialized (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-invalid-period (err u105))
(define-constant err-report-exists (err u106))
(define-constant err-report-not-found (err u107))
(define-constant err-report-finalized (err u108))
(define-constant err-invalid-project (err u109))
(define-constant err-donation-not-found (err u110))
(define-constant err-expenditure-not-found (err u111))
(define-constant err-invalid-input (err u112))

;; Data Variables
(define-data-var organization-name (string-ascii 100) "")
(define-data-var organization-registration (string-ascii 50) "")
(define-data-var is-initialized bool false)
(define-data-var report-counter uint u0)
(define-data-var donation-counter uint u0)
(define-data-var expenditure-counter uint u0)
(define-data-var project-counter uint u0)
(define-data-var total-donations-received uint u0)
(define-data-var total-expenditures-recorded uint u0)

;; Data Maps
(define-map administrators principal bool)

(define-map monthly-reports
  { year: uint, month: uint }
  {
    report-id: uint,
    beneficiaries-reached: uint,
    projects-active: uint,
    programs-completed: uint,
    total-impact-score: uint,
    submission-timestamp: uint,
    submitted-by: principal,
    is-finalized: bool,
    report-hash: (string-ascii 64)
  }
)

(define-map donations
  uint
  {
    donor: principal,
    amount: uint,
    purpose: (string-ascii 200),
    project-id: uint,
    timestamp: uint,
    is-allocated: bool
  }
)

(define-map donor-total-contributions
  principal
  uint
)

(define-map expenditures
  uint
  {
    amount: uint,
    category: (string-ascii 50),
    project-id: uint,
    vendor: (string-ascii 100),
    description: (string-ascii 200),
    timestamp: uint,
    approved-by: principal
  }
)

(define-map projects
  uint
  {
    name: (string-ascii 100),
    budget-allocated: uint,
    total-spent: uint,
    donations-received: uint,
    start-date: uint,
    is-active: bool,
    beneficiary-target: uint,
    beneficiaries-served: uint
  }
)

(define-map project-donations
  { project-id: uint, donation-id: uint }
  bool
)

(define-map project-expenditures
  { project-id: uint, expenditure-id: uint }
  bool
)

;; Authorization Check
(define-private (is-administrator (user principal))
  (or 
    (is-eq user contract-owner)
    (default-to false (map-get? administrators user))
  )
)

;; Initialize Organization
(define-public (initialize-organization (org-name (string-ascii 100)) (registration (string-ascii 50)))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (var-get is-initialized)) err-already-initialized)
    (var-set organization-name org-name)
    (var-set organization-registration registration)
    (var-set is-initialized true)
    (map-set administrators contract-owner true)
    (ok true)
  )
)

;; Add Administrator
(define-public (add-administrator (new-admin principal))
  (begin
    (asserts! (var-get is-initialized) err-not-initialized)
    (asserts! (is-administrator tx-sender) err-not-authorized)
    (ok (map-set administrators new-admin true))
  )
)

;; Remove Administrator
(define-public (remove-administrator (admin principal))
  (begin
    (asserts! (var-get is-initialized) err-not-initialized)
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (not (is-eq admin contract-owner)) err-not-authorized)
    (ok (map-delete administrators admin))
  )
)

;; Submit Monthly Report
(define-public (submit-monthly-report 
    (year uint) 
    (month uint) 
    (beneficiaries uint) 
    (active-projects uint) 
    (completed-programs uint)
    (impact-score uint)
    (report-hash (string-ascii 64))
  )
  (let
    (
      (report-id (+ (var-get report-counter) u1))
      (current-time burn-block-height)
    )
    (asserts! (var-get is-initialized) err-not-initialized)
    (asserts! (is-administrator tx-sender) err-not-authorized)
    (asserts! (and (> month u0) (<= month u12)) err-invalid-period)
    (asserts! (> year u2020) err-invalid-period)
    (asserts! (is-none (map-get? monthly-reports { year: year, month: month })) err-report-exists)
    
    (map-set monthly-reports
      { year: year, month: month }
      {
        report-id: report-id,
        beneficiaries-reached: beneficiaries,
        projects-active: active-projects,
        programs-completed: completed-programs,
        total-impact-score: impact-score,
        submission-timestamp: current-time,
        submitted-by: tx-sender,
        is-finalized: false,
        report-hash: report-hash
      }
    )
    (var-set report-counter report-id)
    (ok report-id)
  )
)

;; Finalize Report
(define-public (finalize-report (year uint) (month uint))
  (let
    (
      (report (unwrap! (map-get? monthly-reports { year: year, month: month }) err-report-not-found))
    )
    (asserts! (var-get is-initialized) err-not-initialized)
    (asserts! (is-administrator tx-sender) err-not-authorized)
    (asserts! (not (get is-finalized report)) err-report-finalized)
    
    (ok (map-set monthly-reports
      { year: year, month: month }
      (merge report { is-finalized: true })
    ))
  )
)

;; Record Donation
(define-public (record-donation (donor principal) (amount uint) (purpose (string-ascii 200)) (project-id uint))
  (let
    (
      (donation-id (+ (var-get donation-counter) u1))
      (current-total (var-get total-donations-received))
      (donor-total (default-to u0 (map-get? donor-total-contributions donor)))
    )
    (asserts! (var-get is-initialized) err-not-initialized)
    (asserts! (is-administrator tx-sender) err-not-authorized)
    (asserts! (> amount u0) err-invalid-amount)
    
    (map-set donations
      donation-id
      {
        donor: donor,
        amount: amount,
        purpose: purpose,
        project-id: project-id,
        timestamp: burn-block-height,
        is-allocated: false
      }
    )
    
    (var-set donation-counter donation-id)
    (var-set total-donations-received (+ current-total amount))
    (map-set donor-total-contributions donor (+ donor-total amount))
    
    (ok donation-id)
  )
)

;; Allocate Donation to Project
(define-public (allocate-donation-to-project (donation-id uint) (project-id uint))
  (let
    (
      (donation (unwrap! (map-get? donations donation-id) err-donation-not-found))
      (project (unwrap! (map-get? projects project-id) err-invalid-project))
      (donation-amount (get amount donation))
    )
    (asserts! (var-get is-initialized) err-not-initialized)
    (asserts! (is-administrator tx-sender) err-not-authorized)
    (asserts! (not (get is-allocated donation)) err-invalid-input)
    
    (map-set donations
      donation-id
      (merge donation { is-allocated: true, project-id: project-id })
    )
    
    (map-set projects
      project-id
      (merge project { donations-received: (+ (get donations-received project) donation-amount) })
    )
    
    (map-set project-donations { project-id: project-id, donation-id: donation-id } true)
    (ok true)
  )
)

;; Record Expenditure
(define-public (record-expenditure 
    (amount uint) 
    (category (string-ascii 50)) 
    (project-id uint) 
    (vendor (string-ascii 100))
    (description (string-ascii 200))
  )
  (let
    (
      (expenditure-id (+ (var-get expenditure-counter) u1))
      (current-total (var-get total-expenditures-recorded))
      (project (unwrap! (map-get? projects project-id) err-invalid-project))
    )
    (asserts! (var-get is-initialized) err-not-initialized)
    (asserts! (is-administrator tx-sender) err-not-authorized)
    (asserts! (> amount u0) err-invalid-amount)
    
    (map-set expenditures
      expenditure-id
      {
        amount: amount,
        category: category,
        project-id: project-id,
        vendor: vendor,
        description: description,
        timestamp: burn-block-height,
        approved-by: tx-sender
      }
    )
    
    (var-set expenditure-counter expenditure-id)
    (var-set total-expenditures-recorded (+ current-total amount))
    
    (map-set projects
      project-id
      (merge project { total-spent: (+ (get total-spent project) amount) })
    )
    
    (map-set project-expenditures { project-id: project-id, expenditure-id: expenditure-id } true)
    (ok expenditure-id)
  )
)

;; Create New Project
(define-public (create-project 
    (project-name (string-ascii 100)) 
    (budget uint) 
    (beneficiary-target uint)
  )
  (let
    (
      (project-id (+ (var-get project-counter) u1))
    )
    (asserts! (var-get is-initialized) err-not-initialized)
    (asserts! (is-administrator tx-sender) err-not-authorized)
    (asserts! (> budget u0) err-invalid-amount)
    
    (map-set projects
      project-id
      {
        name: project-name,
        budget-allocated: budget,
        total-spent: u0,
        donations-received: u0,
        start-date: burn-block-height,
        is-active: true,
        beneficiary-target: beneficiary-target,
        beneficiaries-served: u0
      }
    )
    
    (var-set project-counter project-id)
    (ok project-id)
  )
)

;; Update Project Progress
(define-public (update-project-beneficiaries (project-id uint) (beneficiaries-served uint))
  (let
    (
      (project (unwrap! (map-get? projects project-id) err-invalid-project))
    )
    (asserts! (var-get is-initialized) err-not-initialized)
    (asserts! (is-administrator tx-sender) err-not-authorized)
    (asserts! (get is-active project) err-invalid-project)
    
    (ok (map-set projects
      project-id
      (merge project { beneficiaries-served: beneficiaries-served })
    ))
  )
)

;; Close Project
(define-public (close-project (project-id uint))
  (let
    (
      (project (unwrap! (map-get? projects project-id) err-invalid-project))
    )
    (asserts! (var-get is-initialized) err-not-initialized)
    (asserts! (is-administrator tx-sender) err-not-authorized)
    
    (ok (map-set projects
      project-id
      (merge project { is-active: false })
    ))
  )
)

;; Read-Only Functions

(define-read-only (get-organization-info)
  (ok {
    name: (var-get organization-name),
    registration: (var-get organization-registration),
    total-donations: (var-get total-donations-received),
    total-expenditures: (var-get total-expenditures-recorded),
    total-reports: (var-get report-counter),
    total-projects: (var-get project-counter)
  })
)

(define-read-only (get-monthly-report (year uint) (month uint))
  (ok (map-get? monthly-reports { year: year, month: month }))
)

(define-read-only (get-donation (donation-id uint))
  (ok (map-get? donations donation-id))
)

(define-read-only (get-expenditure (expenditure-id uint))
  (ok (map-get? expenditures expenditure-id))
)

(define-read-only (get-project (project-id uint))
  (ok (map-get? projects project-id))
)

(define-read-only (get-donor-contributions (donor principal))
  (ok (default-to u0 (map-get? donor-total-contributions donor)))
)

(define-read-only (check-administrator (user principal))
  (ok (is-administrator user))
)

(define-read-only (get-transparency-metrics)
  (let
    (
      (total-in (var-get total-donations-received))
      (total-out (var-get total-expenditures-recorded))
      (utilization-rate (if (> total-in u0) (/ (* total-out u100) total-in) u0))
    )
    (ok {
      total-donations: total-in,
      total-expenditures: total-out,
      utilization-percentage: utilization-rate,
      reports-submitted: (var-get report-counter),
      active-projects: (var-get project-counter)
    })
  )
)

(define-read-only (calculate-project-efficiency (project-id uint))
  (match (map-get? projects project-id)
    project
    (let
      (
        (spent (get total-spent project))
        (received (get donations-received project))
        (served (get beneficiaries-served project))
        (target (get beneficiary-target project))
        (completion-rate (if (> target u0) (/ (* served u100) target) u0))
        (cost-per-beneficiary (if (> served u0) (/ spent served) u0))
      )
      (ok (some {
        completion-percentage: completion-rate,
        cost-per-beneficiary: cost-per-beneficiary,
        funds-utilization: (if (> received u0) (/ (* spent u100) received) u0),
        remaining-budget: (if (>= (get budget-allocated project) spent) 
                            (- (get budget-allocated project) spent) 
                            u0)
      }))
    )
    (ok none)
  )
)

;; title: ngo-reporting
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

