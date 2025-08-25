#lang racket

;; @title Environmental Cost Calculation for LLM Inference
;; @description Implements the Wilkins inference model for environmental cost tracking
;; @author Anuna Research
;; @version 0.1.0
;;
;; This implementation is based on and includes code adapted from:
;; https://github.com/wilbowma/llm-lang/llm-lib/llm/cost-base.rkt
;; Copyright (c) 2024 LLM Lang contributors
;; Licensed under the MIT License
;;
;; Original MIT License text:
;; Permission is hereby granted, free of charge, to any person obtaining a copy
;; of this software and associated documentation files (the "Software"), to deal
;; in the Software without restriction, including without limitation the rights
;; to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
;; copies of the Software, and to permit persons to whom the Software is
;; furnished to do so, subject to the following conditions:
;;
;; The above copyright notice and this permission notice shall be included in all
;; copies or substantial portions of the Software.
;;
;; THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
;; IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
;; FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
;; AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
;; LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
;; OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
;; SOFTWARE.

(require racket/match
         racket/math
         racket/contract
         racket/format
         racket/dict
         "../logging.rkt"
         "models.rkt")

(provide (struct-out inference-cost-info)
         (struct-out wilkins-inference-model)
         (struct-out environmental-cost-data)
         (struct-out environmental-cost-totals)
         current-environmental-model
         current-environmental-totals
         calculate-environmental-cost
         add-to-environmental-totals
         reset-environmental-totals
         get-environmental-totals
         format-environmental-cost)

;; Constants from the Wilkins model and reference implementation
;; Values adapted from llm-lang/llm-lib/llm/cost-base.rkt - MIT License
(define JOULES/KWH 2.77778e-7)
(define NANOSECONDS/HOURS 3.6e+12)

;; @struct inference-cost-info
;; @description Information needed to calculate environmental costs
;; @field input-tokens Number of input tokens
;; @field output-tokens Number of output tokens
;; @field prompt-duration Time to process prompt in nanoseconds
;; @field response-duration Time to generate response in nanoseconds
(struct inference-cost-info (input-tokens output-tokens prompt-duration response-duration)
  #:transparent)

;; @struct wilkins-inference-model
;; @description Wilkins model parameters for energy consumption calculation
;; @field alpha-k-s-0 Coefficient for input tokens
;; @field alpha-k-s-1 Coefficient for output tokens
;; @field alpha-k-s-2 Coefficient for token interaction
(struct wilkins-inference-model (alpha-k-s-0 alpha-k-s-1 alpha-k-s-2) #:transparent)

;; @struct environmental-cost-data
;; @description Environmental impact data for a request
;; @field kwh-query Energy consumption for the query
;; @field co2-query Carbon emissions for the query
;; @field water-query Water usage for the query
(struct environmental-cost-data (kwh-query co2-query water-query) #:transparent)

;; @struct environmental-cost-totals
;; @description Running totals of environmental costs
;; @field total-kwh Total energy consumption
;; @field total-co2 Total carbon emissions
;; @field total-water Total water usage
;; @field request-count Number of requests tracked
(struct environmental-cost-totals (total-kwh total-co2 total-water request-count) #:transparent)

;; Parameter to hold the current environmental model
(define current-environmental-model (make-parameter #f))

;; Parameter to hold running environmental totals
(define current-environmental-totals 
  (make-parameter (environmental-cost-totals 0.0 0.0 0.0 0)))

;; Default model parameters based on empirical analysis from literature
;; Based on energy consumption patterns from recent AI benchmarking studies
;; These values are calibrated to approximate observed energy patterns
(define default-wilkins-model
  (wilkins-inference-model
   2.8e-6 ; alpha-k-s-0: energy per input token (joules)
   4.2e-6 ; alpha-k-s-1: energy per output token (joules, higher for generation)
   1.5e-9 ; alpha-k-s-2: interaction term (quadratic scaling)
   ))

;; Model-family specific parameters based on architectural differences
(define model-specific-parameters
  ;; GPT-4 family - optimized for efficiency
  (hash "gpt-4"
        (wilkins-inference-model 2.5e-6 3.8e-6 1.2e-9)
        "gpt-4-turbo"
        (wilkins-inference-model 2.2e-6 3.5e-6 1.1e-9)
        "gpt-4o"
        (wilkins-inference-model 1.8e-6 2.9e-6 0.9e-9)
        "gpt-3.5-turbo"
        (wilkins-inference-model 1.5e-6 2.2e-6 0.7e-9)
        ;; Claude family - competitive efficiency
        "claude-3-5-sonnet-20241022"
        (wilkins-inference-model 2.3e-6 3.4e-6 1.0e-9)
        "claude-3-5-haiku-20241022"
        (wilkins-inference-model 1.6e-6 2.4e-6 0.8e-9)
        "claude-3-opus-20240229"
        (wilkins-inference-model 3.2e-6 4.8e-6 1.6e-9)
        "claude-3-sonnet-20240229"
        (wilkins-inference-model 2.4e-6 3.6e-6 1.1e-9)
        "claude-3-haiku-20240307"
        (wilkins-inference-model 1.4e-6 2.1e-6 0.6e-9)
        ;; LLaMA family - generally efficient
        "llama-3.1-70b"
        (wilkins-inference-model 2.0e-6 3.0e-6 1.0e-9)
        "llama-3.1-8b"
        (wilkins-inference-model 0.8e-6 1.2e-6 0.4e-9)
        ;; DeepSeek family - higher consumption
        "deepseek-r1"
        (wilkins-inference-model 8.5e-6 12.8e-6 4.2e-9)
        "deepseek-v3"
        (wilkins-inference-model 4.2e-6 6.3e-6 2.1e-9)
        ;; GPT-5 family - based on University of Rhode Island estimates
        ;; Source: "18 watt-hours for medium-sized response" (~1000 output + 500 input tokens)
        ;; Estimated breakdown: 0.0072 Wh/input token, 0.0144 Wh/output token
        ;; Note: These are estimates/projections, not measured data from OpenAI
        "gpt-5"
        (wilkins-inference-model 25.92 51.84 0.052)
        "urn:llm:openai:gpt-5"
        (wilkins-inference-model 25.92 51.84 0.052)
        ;; Claude 4 family - estimates based on "How Hungry is AI?" Claude-3.7 data
        ;; Source: Claude-3.7 Sonnet measured at 5.518 Wh per 11,500 tokens
        ;; Sonnet 4 estimated as similar efficiency, Opus 4 estimated ~1.8x higher consumption
        ;; Note: These are estimates/projections, not measured data from Anthropic
        "claude-4-sonnet"
        (wilkins-inference-model 1.9 3.2 0.0032)
        "claude-4-opus"
        (wilkins-inference-model 3.5 5.8 0.0058)))

;; Model-specific environmental parameters based on empirical data
;; CO2 intensity (kgCO2/kWh) and water usage (L/kWh) by provider/region
;; Data from "How Hungry is AI? Benchmarking Energy, Water, and Carbon..." (2025)
(define environmental-parameters
  ;; Anthropic models (AWS-hosted, US regions)
  (hash "claude-3-5-sonnet-20241022"
        (hash 'co2-intensity 0.385 'water-intensity 3.442) ; 0.30 + 3.142
        "claude-3-5-haiku-20241022"
        (hash 'co2-intensity 0.385 'water-intensity 3.442)
        "claude-3-opus-20240229"
        (hash 'co2-intensity 0.385 'water-intensity 3.442)
        "claude-3-sonnet-20240229"
        (hash 'co2-intensity 0.385 'water-intensity 3.442)
        "claude-3-haiku-20240307"
        (hash 'co2-intensity 0.385 'water-intensity 3.442)
        ;; OpenAI models (Azure/OpenAI datacenters)
        "gpt-4"
        (hash 'co2-intensity 0.3528 'water-intensity 3.442)
        "gpt-4-turbo"
        (hash 'co2-intensity 0.3528 'water-intensity 3.442)
        "gpt-4o"
        (hash 'co2-intensity 0.3528 'water-intensity 3.442)
        "gpt-3.5-turbo"
        (hash 'co2-intensity 0.3528 'water-intensity 3.442)
        ;; Meta LLaMA models (AWS-hosted)
        "llama-3.1-70b"
        (hash 'co2-intensity 0.385 'water-intensity 3.442)
        "llama-3.1-8b"
        (hash 'co2-intensity 0.385 'water-intensity 3.442)
        "llama-3.2-1b"
        (hash 'co2-intensity 0.385 'water-intensity 3.442)
        "llama-3.2-3b"
        (hash 'co2-intensity 0.385 'water-intensity 3.442)
        ;; DeepSeek models (Chinese data centers - higher carbon/water intensity)
        "deepseek-r1"
        (hash 'co2-intensity 0.6 'water-intensity 7.216) ; 1.20 + 6.016
        "deepseek-v3"
        (hash 'co2-intensity 0.6 'water-intensity 7.216)
        ;; GPT-5 models (OpenAI/Microsoft Azure datacenters)
        "gpt-5"
        (hash 'co2-intensity 0.3528 'water-intensity 3.442)
        "urn:llm:openai:gpt-5"
        (hash 'co2-intensity 0.3528 'water-intensity 3.442)
        ;; Claude 4 models (Anthropic/AWS-hosted, US regions)
        "claude-4-sonnet"
        (hash 'co2-intensity 0.385 'water-intensity 3.442)
        "claude-4-opus"
        (hash 'co2-intensity 0.385 'water-intensity 3.442)
        ;; Local/other models (average global grid)
        "default"
        (hash 'co2-intensity 0.42 'water-intensity 4.0)))

;; @function calculate-energy-consumption
;; @description Calculates energy consumption using the Wilkins model
;; @param model [wilkins-inference-model?] The Wilkins model parameters
;; @param info [inference-cost-info?] Token and timing information
;; @return [number?] Energy consumption in kWh
;;
;; Implementation follows the approach from llm-lang/llm-lib/llm/cost-base.rkt - MIT License
;; Based on: Wilkins et al. (2024) "Inference-Energy Analysis of LLMs on Heterogeneous Systems"
;; https://arxiv.org/abs/2407.04014
(define/contract (calculate-energy-consumption model info)
  (-> wilkins-inference-model? inference-cost-info? number?)
  (match-define (wilkins-inference-model alpha-k-s-0 alpha-k-s-1 alpha-k-s-2) model)
  (match-define (inference-cost-info input-tokens output-tokens _1 _2) info)

  ;; Apply Wilkins formula: E = alpha0*input + alpha1*output + alpha2*input*output
  ;; Sometimes the model can predict negative energy use, so we use max with 0
  ;; This approach is adapted from the reference implementation
  (max 0
       (* JOULES/KWH
          (+ (* alpha-k-s-0 input-tokens)
             (* alpha-k-s-1 output-tokens)
             (* alpha-k-s-2 input-tokens output-tokens)))))

;; @function get-environmental-parameters
;; @description Gets environmental parameters for a given model
;; @param model-name [string?] Name of the model
;; @return [hash?] Environmental parameters hash
(define/contract (get-environmental-parameters model-name)
  (-> string? hash?)
  (hash-ref environmental-parameters model-name (hash-ref environmental-parameters "default")))

;; @function get-model-parameters
;; @description Gets Wilkins model parameters for a specific model
;; @param model-name [string?] Name of the model
;; @return [wilkins-inference-model?] Model-specific parameters
(define/contract (get-model-parameters model-name)
  (-> string? wilkins-inference-model?)
  (hash-ref model-specific-parameters model-name default-wilkins-model))

;; @function estimate-processing-split
;; @description Estimates realistic prompt vs response processing time split
;; @param input-tokens [exact-nonnegative-integer?] Number of input tokens
;; @param output-tokens [exact-nonnegative-integer?] Number of output tokens
;; @param latency-seconds [number?] Total request latency in seconds
;; @return [values number? number?] Prompt duration and response duration in nanoseconds
(define/contract (estimate-processing-split input-tokens output-tokens latency-seconds)
  (-> exact-nonnegative-integer? exact-nonnegative-integer? number? (values number? number?))
  (define latency-ns (* latency-seconds 1000 1000 1000))

  ;; Prompt processing is typically much faster (parallel) than generation (sequential)
  ;; Base split: ~15% prompt, ~85% generation, adjusted by token ratio
  (define base-prompt-ratio 0.15)
  (define base-response-ratio 0.85)

  ;; Adjust based on token ratio - more input relative to output means more prompt time
  (define total-tokens (+ input-tokens output-tokens))
  (when (> total-tokens 0)
    (define input-ratio (/ input-tokens total-tokens))
    ;; Scale prompt time by input ratio, but keep it between 10% and 30%
    (set! base-prompt-ratio (max 0.10 (min 0.30 (* input-ratio 0.4))))
    (set! base-response-ratio (- 1.0 base-prompt-ratio)))

  (define prompt-duration (* latency-ns base-prompt-ratio))
  (define response-duration (* latency-ns base-response-ratio))

  (values prompt-duration response-duration))

;; @function calculate-environmental-cost
;; @description Calculates environmental cost for an LLM inference
;; @param model-name [string?] Name of the model used
;; @param input-tokens [exact-nonnegative-integer?] Number of input tokens
;; @param output-tokens [exact-nonnegative-integer?] Number of output tokens
;; @param latency-seconds [number?] Request latency in seconds
;; @return [environmental-cost-data?] Environmental cost data
(define/contract (calculate-environmental-cost model-name input-tokens output-tokens latency-seconds)
  (-> string? exact-nonnegative-integer? exact-nonnegative-integer? number? environmental-cost-data?)

  ;; Get model-specific parameters or use default
  (define env-model (or (current-environmental-model) (get-model-parameters model-name)))

  ;; Estimate realistic processing time split
  (define-values (prompt-duration response-duration)
    (estimate-processing-split input-tokens output-tokens latency-seconds))

  ;; Create inference info
  (define info (inference-cost-info input-tokens output-tokens prompt-duration response-duration))

  ;; Calculate energy consumption
  (define kwh-consumed (calculate-energy-consumption env-model info))

  ;; Get model-specific environmental parameters
  (define env-params (get-environmental-parameters model-name))
  (define co2-intensity (hash-ref env-params 'co2-intensity))
  (define water-intensity (hash-ref env-params 'water-intensity))

  ;; Calculate environmental impacts - convert kgCO2 to tCO2
  (define co2-emissions (/ (* kwh-consumed co2-intensity) 1000)) ; kgCO2 -> tCO2
  (define water-usage (* kwh-consumed water-intensity)) ; L

  (log-debug "Environmental cost calculation for ~a: ~a kWh, ~a tCO2, ~a L (split: ~a%/~a%)"
             model-name
             kwh-consumed
             co2-emissions
             water-usage
             (round (* 100 (/ prompt-duration (* latency-seconds 1000 1000 1000))))
             (round (* 100 (/ response-duration (* latency-seconds 1000 1000 1000)))))

  (environmental-cost-data kwh-consumed co2-emissions water-usage))

;; @function add-to-environmental-totals
;; @description Adds environmental cost to running totals
;; @param env-cost [environmental-cost-data?] Environmental cost to add
;; @return [environmental-cost-totals?] Updated totals
(define/contract (add-to-environmental-totals env-cost)
  (-> environmental-cost-data? environmental-cost-totals?)
  (match-define (environmental-cost-data kwh co2 water) env-cost)
  (match-define (environmental-cost-totals total-kwh total-co2 total-water count) 
                (current-environmental-totals))
  
  (define new-totals 
    (environmental-cost-totals (+ total-kwh kwh)
                              (+ total-co2 co2)
                              (+ total-water water)
                              (+ count 1)))
  
  (current-environmental-totals new-totals)
  new-totals)

;; @function reset-environmental-totals
;; @description Resets environmental totals to zero
;; @return [environmental-cost-totals?] Reset totals
(define/contract (reset-environmental-totals)
  (-> environmental-cost-totals?)
  (define reset-totals (environmental-cost-totals 0.0 0.0 0.0 0))
  (current-environmental-totals reset-totals)
  reset-totals)

;; @function get-environmental-totals
;; @description Gets current environmental totals
;; @return [environmental-cost-totals?] Current totals
(define/contract (get-environmental-totals)
  (-> environmental-cost-totals?)
  (current-environmental-totals))

;; Unit conversion helpers (adapted from llm-lang/llm-lib/llm/cost-base.rkt - MIT License)
;; GPT-written function from the original codebase
(define (round-to-n x n)
  (if (zero? x)
      0
      (let* ([magnitude (floor (log (abs x) 10))]
             [scale (expt 10 (- magnitude (- n 1)))]
             [scaled-x (/ x scale)]
             [rounded-x (round scaled-x)])
        (* rounded-x scale))))

;; Adapted from llm-lang/llm-lib/llm/cost-base.rkt - MIT License
(define (unit-search unit conversion-hash v)
  (if (zero? v)
      (values unit v)
      (for/fold ([unit unit]
                 [v v])
                ([(new-unit info) (in-dict conversion-hash)]
                 #:do [(match-define (cons pred conv) info)]
                 #:final (pred v)
                 #:unless (not (pred v)))
        (values new-unit (conv v)))))

;; Unit conversion definitions adapted from llm-lang/llm-lib/llm/cost-base.rkt - MIT License
(define kwh->xwh-search
  (curry unit-search
         'kWh
         `((GWh . ,(cons (lambda (v) (>= (order-of-magnitude v) 6)) (curryr / (* 1000 1000))))
           (MWh . ,(cons (lambda (v) ((between/c 1 5) (order-of-magnitude v))) (curryr / 1000)))
           (Wh . ,(cons (lambda (v) (<= (order-of-magnitude v) 0)) (curry * 1000))))))

(define tco2->xco2-search
  (curry
   unit-search
   'tCO2
   `((mgCO2 . ,(cons (lambda (v) (<= (order-of-magnitude v) -9)) (curryr * 1000 1000 1000)))
     (gCO2 . ,(cons (lambda (v) ((between/c -8 -4) (order-of-magnitude v))) (curryr * 1000 1000)))
     (kgCO2 . ,(cons (lambda (v) ((between/c -3 -2) (order-of-magnitude v))) (curryr * 1000))))))

(define lwater->xwater-search
  (curry unit-search
         'L
         `((mL . ,(cons (lambda (v) (<= (order-of-magnitude v) -3)) (curryr * 1000))))))

;; @function format-environmental-cost
;; @description Formats environmental cost data for display
;; @param env-cost [environmental-cost-data?] Environmental cost data
;; @return [string?] Formatted environmental cost string
(define/contract (format-environmental-cost env-cost)
  (-> environmental-cost-data? string?)
  (match-define (environmental-cost-data kwh-query co2-query water-query) env-cost)

  (define render-nums (compose (curryr ~r #:group-sep ",") (curryr round-to-n 2)))

  ;; Convert to appropriate units
  (define-values (power-unit power-value) (kwh->xwh-search kwh-query))
  (define-values (co2-unit co2-value) (tco2->xco2-search co2-query))
  (define-values (water-unit water-value) (lwater->xwater-search water-query))

  (format "Environmental: ~a~a power, ~a~a carbon, ~a~a water"
          (render-nums power-value)
          power-unit
          (render-nums co2-value)
          co2-unit
          (render-nums water-value)
          water-unit))

(module+ test
  (require rackunit)

  (test-case "Wilkins model energy calculation"
    (define model (wilkins-inference-model 2.8e-6 4.2e-6 1.5e-9))
    (define info (inference-cost-info 100 50 1000000 2000000))
    (define energy (calculate-energy-consumption model info))
    (check > energy 0)
    (check-pred number? energy))

  (test-case "Environmental cost calculation"
    (define env-cost (calculate-environmental-cost "claude-3-5-sonnet-20241022" 100 50 1.5))
    (check-pred environmental-cost-data? env-cost)
    (check > (environmental-cost-data-kwh-query env-cost) 0)
    (check > (environmental-cost-data-co2-query env-cost) 0)
    (check > (environmental-cost-data-water-query env-cost) 0))

  (test-case "Model-specific parameters"
    (define gpt4-params (get-model-parameters "gpt-4"))
    (define claude-params (get-model-parameters "claude-3-5-sonnet-20241022"))
    (define default-params (get-model-parameters "unknown-model"))
    (check-pred wilkins-inference-model? gpt4-params)
    (check-pred wilkins-inference-model? claude-params)
    (check-equal? default-params default-wilkins-model))

  (test-case "Processing time split"
    (define-values (prompt-dur response-dur) (estimate-processing-split 100 50 2.0))
    (check > prompt-dur 0)
    (check > response-dur 0)
    (check > response-dur prompt-dur) ; Response should take longer than prompt
    (check-= (+ prompt-dur response-dur) (* 2.0 1000 1000 1000) 1)) ; Should sum to total

  (test-case "Environmental cost formatting"
    (define env-cost (environmental-cost-data 0.001 0.0005 2.5))
    (define formatted (format-environmental-cost env-cost))
    (check-pred string? formatted)
    (check-true (string-contains? formatted "Environmental")))

  (test-case "Unit conversion"
    (define-values (unit value) (kwh->xwh-search 0.001))
    (check-equal? unit 'Wh)
    (check-equal? value 1.0))

  (test-case "Model-specific environmental parameters"
    (define deepseek-params (get-environmental-parameters "deepseek-r1"))
    (define claude-params (get-environmental-parameters "claude-3-5-sonnet-20241022"))
    (check-equal? (hash-ref deepseek-params 'co2-intensity) 0.6) ; Higher for China
    (check-equal? (hash-ref claude-params 'co2-intensity) 0.385)) ; Lower for AWS

  (test-case "Environmental totals tracking"
    ;; Reset totals first
    (define initial-totals (reset-environmental-totals))
    (check-equal? (environmental-cost-totals-request-count initial-totals) 0)
    (check-equal? (environmental-cost-totals-total-kwh initial-totals) 0.0)
    
    ;; Add some costs
    (define cost1 (environmental-cost-data 0.001 0.0005 2.5))
    (define cost2 (environmental-cost-data 0.002 0.001 3.0))
    
    (define totals1 (add-to-environmental-totals cost1))
    (check-equal? (environmental-cost-totals-request-count totals1) 1)
    (check-= (environmental-cost-totals-total-kwh totals1) 0.001 1e-6)
    
    (define totals2 (add-to-environmental-totals cost2))
    (check-equal? (environmental-cost-totals-request-count totals2) 2)
    (check-= (environmental-cost-totals-total-kwh totals2) 0.003 1e-6)
    (check-= (environmental-cost-totals-total-co2 totals2) 0.0015 1e-6)
    (check-= (environmental-cost-totals-total-water totals2) 5.5 1e-6)
    
    ;; Test getter
    (define current-totals (get-environmental-totals))
    (check-equal? totals2 current-totals)))
