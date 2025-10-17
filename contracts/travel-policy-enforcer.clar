;; Travel Policy Enforcer Contract
;; Enforces corporate travel policies, manages booking approvals,
;; tracks expense limits, and optimizes travel spending

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u500))
(define-constant ERR_POLICY_NOT_FOUND (err u501))
(define-constant ERR_REQUEST_EXISTS (err u502))
(define-constant ERR_REQUEST_NOT_FOUND (err u503))
(define-constant ERR_INVALID_AMOUNT (err u504))
(define-constant ERR_POLICY_VIOLATION (err u505))
(define-constant ERR_BUDGET_EXCEEDED (err u506))
(define-constant ERR_INVALID_STATUS (err u507))
(define-constant ERR_EMPLOYEE_NOT_FOUND (err u508))

;; Request Status Constants
(define-constant STATUS_PENDING u1)
(define-constant STATUS_APPROVED u2)
(define-constant STATUS_REJECTED u3)
(define-constant STATUS_CANCELLED u4)

;; Travel Class Constants
(define-constant CLASS_ECONOMY u1)
(define-constant CLASS_PREMIUM u2)
(define-constant CLASS_BUSINESS u3)
(define-constant CLASS_FIRST u4)

;; Policy Type Constants
(define-constant POLICY_FLIGHT u1)
(define-constant POLICY_HOTEL u2)
(define-constant POLICY_TRANSPORT u3)
(define-constant POLICY_MEAL u4)
(define-constant POLICY_GENERAL u5)

;; Data Maps and Variables
(define-map travel-policies
  { policy-id: (string-ascii 50) }
  {
    policy-type: uint,
    max-amount: uint,
    allowed-class: uint,
    advance-booking-days: uint,
    requires-approval: bool,
    approval-threshold: uint,
    valid-from: uint,
    valid-until: uint,
    description: (string-ascii 200),
    created-by: principal
  }
)

(define-map travel-requests
  { request-id: (string-ascii 50) }
  {
    employee-id: (string-ascii 50),
    destination: (string-ascii 100),
    departure-date: uint,
    return-date: uint,
    estimated-cost: uint,
    actual-cost: uint,
    travel-class: uint,
    business-justification: (string-ascii 300),
    status: uint,
    approved-by: principal,
    approval-date: uint,
    policy-violations: (list 10 (string-ascii 50)),
    created-by: principal,
    created-at: uint
  }
)

(define-map employee-profiles
  { employee-id: (string-ascii 50) }
  {
    name: (string-ascii 100),
    department: (string-ascii 50),
    level: uint,
    annual-budget: uint,
    used-budget: uint,
    manager: principal,
    travel-privileges: (list 10 uint),
    active: bool,
    registered-by: principal
  }
)

(define-map approval-hierarchy
  { approver: principal }
  {
    approval-limit: uint,
    departments: (list 20 (string-ascii 50)),
    can-override: bool,
    level: uint,
    active: bool
  }
)

(define-map budget-tracking
  { budget-id: (string-ascii 50) }
  {
    department: (string-ascii 50),
    budget-period: uint,
    total-budget: uint,
    used-budget: uint,
    available-budget: uint,
    last-updated: uint,
    manager: principal
  }
)

(define-map policy-violations
  { violation-id: (string-ascii 50) }
  {
    request-id: (string-ascii 50),
    policy-id: (string-ascii 50),
    violation-type: (string-ascii 50),
    severity: uint,
    amount-exceeded: uint,
    description: (string-ascii 200),
    waived: bool,
    waived-by: principal
  }
)

(define-data-var next-violation-id uint u1)
(define-data-var total-requests uint u0)
(define-data-var total-approved uint u0)
(define-data-var total-violations uint u0)

;; Private Functions
(define-private (is-authorized (user principal))
  (or (is-eq user CONTRACT_OWNER) (is-approver user))
)

(define-private (is-approver (user principal))
  (match (map-get? approval-hierarchy { approver: user })
    approver-data (get active approver-data)
    false
  )
)

(define-private (validate-status (status uint))
  (and (>= status STATUS_PENDING) (<= status STATUS_CANCELLED))
)

(define-private (validate-travel-class (class uint))
  (and (>= class CLASS_ECONOMY) (<= class CLASS_FIRST))
)

(define-private (check-policy-compliance 
  (policy-type uint) 
  (amount uint) 
  (travel-class uint)
  (advance-days uint)
  )
  (match (get-policy-by-type policy-type)
    policy (and 
             (<= amount (get max-amount policy))
             (<= travel-class (get allowed-class policy))
             (>= advance-days (get advance-booking-days policy)))
    false
  )
)

(define-private (calculate-advance-days (departure-date uint))
  (if (> departure-date stacks-block-height)
    (- departure-date stacks-block-height)
    u0
  )
)

(define-private (get-policy-by-type (policy-type uint))
  ;; Simplified: returns default policy for demonstration
  (some {
    max-amount: u10000,
    allowed-class: CLASS_BUSINESS,
    advance-booking-days: u7
  })
)

(define-private (calculate-budget-utilization (used uint) (total uint))
  (if (> total u0)
    (/ (* used u100) total)
    u0
  )
)

;; Public Functions

;; Create travel policy
(define-public (create-travel-policy
  (policy-id (string-ascii 50))
  (policy-type uint)
  (max-amount uint)
  (allowed-class uint)
  (advance-booking-days uint)
  (requires-approval bool)
  (approval-threshold uint)
  (description (string-ascii 200))
  )
  (begin
    (asserts! (is-authorized tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-none (map-get? travel-policies { policy-id: policy-id })) ERR_REQUEST_EXISTS)
    (asserts! (validate-travel-class allowed-class) ERR_INVALID_AMOUNT)
    (asserts! (> max-amount u0) ERR_INVALID_AMOUNT)
    
    (map-set travel-policies
      { policy-id: policy-id }
      {
        policy-type: policy-type,
        max-amount: max-amount,
        allowed-class: allowed-class,
        advance-booking-days: advance-booking-days,
        requires-approval: requires-approval,
        approval-threshold: approval-threshold,
        valid-from: stacks-block-height,
        valid-until: (+ stacks-block-height u52560), ;; ~1 year
        description: description,
        created-by: tx-sender
      }
    )
    (ok policy-id)
  )
)

;; Create travel request
(define-public (create-travel-request
  (request-id (string-ascii 50))
  (employee-id (string-ascii 50))
  (destination (string-ascii 100))
  (departure-date uint)
  (return-date uint)
  (estimated-cost uint)
  (travel-class uint)
  (business-justification (string-ascii 300))
  )
  (begin
    (asserts! (is-none (map-get? travel-requests { request-id: request-id })) ERR_REQUEST_EXISTS)
    (asserts! (is-some (map-get? employee-profiles { employee-id: employee-id })) ERR_EMPLOYEE_NOT_FOUND)
    (asserts! (validate-travel-class travel-class) ERR_INVALID_AMOUNT)
    (asserts! (> estimated-cost u0) ERR_INVALID_AMOUNT)
    (asserts! (> departure-date stacks-block-height) ERR_INVALID_AMOUNT)
    (asserts! (> return-date departure-date) ERR_INVALID_AMOUNT)
    
    (let (
      (advance-days (calculate-advance-days departure-date))
      (employee (unwrap! (map-get? employee-profiles { employee-id: employee-id }) ERR_EMPLOYEE_NOT_FOUND))
      (budget-check (< (+ (get used-budget employee) estimated-cost) (get annual-budget employee)))
    )
      (asserts! budget-check ERR_BUDGET_EXCEEDED)
      
      (map-set travel-requests
        { request-id: request-id }
        {
          employee-id: employee-id,
          destination: destination,
          departure-date: departure-date,
          return-date: return-date,
          estimated-cost: estimated-cost,
          actual-cost: u0,
          travel-class: travel-class,
          business-justification: business-justification,
          status: STATUS_PENDING,
          approved-by: tx-sender,
          approval-date: u0,
          policy-violations: (list),
          created-by: tx-sender,
          created-at: stacks-block-height
        }
      )
      
      (var-set total-requests (+ (var-get total-requests) u1))
      (ok request-id)
    )
  )
)

;; Approve travel request
(define-public (approve-travel-request
  (request-id (string-ascii 50))
  (approval-notes (string-ascii 200))
  )
  (begin
    (asserts! (is-authorized tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-some (map-get? travel-requests { request-id: request-id })) ERR_REQUEST_NOT_FOUND)
    
    (let (
      (request (unwrap! (map-get? travel-requests { request-id: request-id }) ERR_REQUEST_NOT_FOUND))
      (employee-id (get employee-id request))
      (estimated-cost (get estimated-cost request))
    )
      (asserts! (is-eq (get status request) STATUS_PENDING) ERR_INVALID_STATUS)
      
      ;; Update request status
      (map-set travel-requests
        { request-id: request-id }
        (merge request {
          status: STATUS_APPROVED,
          approved-by: tx-sender,
          approval-date: stacks-block-height
        })
      )
      
      ;; Update employee budget
      (match (map-get? employee-profiles { employee-id: employee-id })
        employee (map-set employee-profiles
                   { employee-id: employee-id }
                   (merge employee {
                     used-budget: (+ (get used-budget employee) estimated-cost)
                   }))
        false
      )
      
      (var-set total-approved (+ (var-get total-approved) u1))
      (ok true)
    )
  )
)

;; Register employee profile
(define-public (register-employee
  (employee-id (string-ascii 50))
  (name (string-ascii 100))
  (department (string-ascii 50))
  (level uint)
  (annual-budget uint)
  (manager principal)
  )
  (begin
    (asserts! (is-authorized tx-sender) ERR_UNAUTHORIZED)
    (asserts! (> annual-budget u0) ERR_INVALID_AMOUNT)
    
    (map-set employee-profiles
      { employee-id: employee-id }
      {
        name: name,
        department: department,
        level: level,
        annual-budget: annual-budget,
        used-budget: u0,
        manager: manager,
        travel-privileges: (list CLASS_ECONOMY CLASS_PREMIUM),
        active: true,
        registered-by: tx-sender
      }
    )
    (ok employee-id)
  )
)

;; Register approver
(define-public (register-approver
  (approver principal)
  (approval-limit uint)
  (departments (list 20 (string-ascii 50)))
  (level uint)
  )
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    (map-set approval-hierarchy
      { approver: approver }
      {
        approval-limit: approval-limit,
        departments: departments,
        can-override: (> level u3),
        level: level,
        active: true
      }
    )
    (ok true)
  )
)

;; Track budget utilization
(define-public (update-budget-tracking
  (budget-id (string-ascii 50))
  (department (string-ascii 50))
  (total-budget uint)
  (used-budget uint)
  )
  (begin
    (asserts! (is-authorized tx-sender) ERR_UNAUTHORIZED)
    (asserts! (>= total-budget used-budget) ERR_BUDGET_EXCEEDED)
    
    (map-set budget-tracking
      { budget-id: budget-id }
      {
        department: department,
        budget-period: u12, ;; 12 months
        total-budget: total-budget,
        used-budget: used-budget,
        available-budget: (- total-budget used-budget),
        last-updated: stacks-block-height,
        manager: tx-sender
      }
    )
    (ok budget-id)
  )
)

;; Update request status
(define-public (update-request-status
  (request-id (string-ascii 50))
  (new-status uint)
  (notes (string-ascii 200))
  )
  (begin
    (asserts! (is-authorized tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-some (map-get? travel-requests { request-id: request-id })) ERR_REQUEST_NOT_FOUND)
    (asserts! (validate-status new-status) ERR_INVALID_STATUS)
    
    (let (
      (request (unwrap! (map-get? travel-requests { request-id: request-id }) ERR_REQUEST_NOT_FOUND))
    )
      (map-set travel-requests
        { request-id: request-id }
        (merge request { status: new-status })
      )
      (ok true)
    )
  )
)

;; Record policy violation
(define-public (record-policy-violation
  (request-id (string-ascii 50))
  (policy-id (string-ascii 50))
  (violation-type (string-ascii 50))
  (severity uint)
  (amount-exceeded uint)
  (description (string-ascii 200))
  )
  (let (
    (violation-id (uint-to-string (var-get next-violation-id)))
  )
    (asserts! (is-authorized tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-some (map-get? travel-requests { request-id: request-id })) ERR_REQUEST_NOT_FOUND)
    
    (map-set policy-violations
      { violation-id: violation-id }
      {
        request-id: request-id,
        policy-id: policy-id,
        violation-type: violation-type,
        severity: severity,
        amount-exceeded: amount-exceeded,
        description: description,
        waived: false,
        waived-by: tx-sender
      }
    )
    
    (var-set next-violation-id (+ (var-get next-violation-id) u1))
    (var-set total-violations (+ (var-get total-violations) u1))
    (ok violation-id)
  )
)

;; Read-only functions
(define-read-only (get-travel-policy (policy-id (string-ascii 50)))
  (map-get? travel-policies { policy-id: policy-id })
)

(define-read-only (get-travel-request (request-id (string-ascii 50)))
  (map-get? travel-requests { request-id: request-id })
)

(define-read-only (get-employee-profile (employee-id (string-ascii 50)))
  (map-get? employee-profiles { employee-id: employee-id })
)

(define-read-only (get-budget-tracking (budget-id (string-ascii 50)))
  (map-get? budget-tracking { budget-id: budget-id })
)

(define-read-only (get-policy-violation (violation-id (string-ascii 50)))
  (map-get? policy-violations { violation-id: violation-id })
)

(define-read-only (get-approval-stats)
  (let (
    (total (var-get total-requests))
    (approved (var-get total-approved))
  )
    {
      total-requests: total,
      approved-requests: approved,
      pending-requests: (- total approved),
      approval-rate: (if (> total u0) (/ (* approved u100) total) u0)
    }
  )
)

(define-read-only (get-employee-budget-utilization (employee-id (string-ascii 50)))
  (match (map-get? employee-profiles { employee-id: employee-id })
    employee (some {
                budget-utilization: (calculate-budget-utilization 
                                      (get used-budget employee) 
                                      (get annual-budget employee)),
                used-budget: (get used-budget employee),
                total-budget: (get annual-budget employee),
                available-budget: (- (get annual-budget employee) (get used-budget employee))
              })
    none
  )
)

(define-read-only (is-request-compliant (request-id (string-ascii 50)))
  (match (map-get? travel-requests { request-id: request-id })
    request (let (
              (advance-days (calculate-advance-days (get departure-date request)))
              (compliant (check-policy-compliance 
                           POLICY_GENERAL 
                           (get estimated-cost request)
                           (get travel-class request)
                           advance-days))
            )
            (some compliant))
    none
  )
)

;; Helper function to convert int to string (simplified)
(define-private (uint-to-string (value uint))
  (if (is-eq value u0) "0"
  (if (is-eq value u1) "1"
  (if (is-eq value u2) "2"
  (if (is-eq value u3) "3"
  (if (is-eq value u4) "4"
  (if (is-eq value u5) "5"
  "6"))))))
)
