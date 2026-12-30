# MopMatch marketplace build specification

Status: implementation blueprint. This document is not evidence that backend services are connected or that live bookings/payments are enabled.

## Product structure

- MopMatch is the customer-facing marketplace.
- MopMatchers is the provider-facing business portal.
- Both experiences use one identity system, one database, one booking engine and one payment ledger.
- Providers are independent businesses, not employees. They choose their own services, rates, crew size, service areas, availability and which requests to accept.
- Initial service market: Spokane, Washington. Market expansion is controlled by supported service areas.

## Platform foundations

Use Supabase for managed PostgreSQL, authentication, row-level security and private object storage. Use Stripe Connect for marketplace payment collection, connected provider accounts and payouts. Keep secrets server-side. The exact integration setup and account onboarding must be completed before live credentials or production transactions are enabled.

Recommended application architecture:
- TypeScript server-side API deployed on Vercel.
- Supabase Auth for customer/provider/admin identity.
- PostgreSQL as the source of truth.
- Supabase private Storage bucket for customer request photos and provider verification references/credential metadata (never raw ID document images).
- Stripe Connect for customer charges and provider transfers.
- Webhook-driven payment and booking state transitions with idempotency.
- Transactional outbox/background processing for notifications and reconciliation.

## Core data model

### Identity and authorization
- profiles: auth user ID, display name, email, phone, account status, created/updated timestamps.
- user_roles: user ID, role (customer, provider, admin), status. A person may have customer and provider roles.
- provider_businesses: owner user ID, business name, description, contact details, service region, verification status, business status.
- provider_members: business ID, user ID, role and permissions for multi-person businesses.

### Provider marketplace
- provider_services: business ID, service category, description, enabled status, custom service metadata.
- provider_rates: business ID, service ID, hourly rate per cleaner, currency, effective dates.
- provider_crew_settings: business ID, default crew size and allowed crew size.
- provider_availability: business ID, weekday, time block (morning 06:00–12:00, afternoon 12:00–17:00, evening 17:00–22:00), enabled status.
- provider_service_zones: business ID, zone geometry or validated postal-code coverage, travel surcharge and active status.
- provider_addons: business ID, name, description, price and pricing method.
- provider_credentials: business ID, credential type, issuer, reference, verification status and expiry date.
- provider_recognition: business ID, Elite/Premier status, award/review dates and evidence references.

### Customer and bookings
- customer_profiles: user ID, preferred contact, home/cleaning preferences.
- cleaning_blueprints: customer ID, property type, room/area details, instructions and reusable preferences.
- booking_requests: customer ID, service, address/ZIP, requested date/time block, written description, requested crew/service details, status.
- booking_photos: booking ID, private object key, content type, size, upload owner and created time.
- booking_quotes: booking ID, provider business ID, hourly rate per cleaner, crew size, minimum hours, add-ons, travel surcharge, subtotal, commission and total, quote expiry.
- bookings: customer ID, provider business ID, accepted quote ID, scheduled start/end, minimum duration, status, completion code hash, completion timestamps.
- booking_events: append-only audit trail of request, quote, accept, reschedule, cancellation, completion and dispute events.
- reviews: booking ID, customer ID, provider ID, rating, review text, honest-review incentive disclosure and reward status.
- customer_credits: customer ID, source booking/review, amount, state and expiry.
- messages: booking ID, sender, recipient, message body, attachment metadata and timestamps.

### Payments and risk
- payment_intents: booking ID, Stripe IDs, amount, currency, state and idempotency key.
- provider_transfers: booking ID, connected account ID, amount, transfer ID, state and payout reconciliation metadata.
- commission_ledger: booking ID, gross, 15% platform commission, provider share, processor fees, adjustments and currency.
- refunds_disputes: Stripe reference, booking ID, amount, reason, state and resolution.
- verification_checks: provider ID, third-party session/reference, outcome, status and timestamps. Do not store raw government ID images or document numbers.
- audit_logs: actor, action, entity, entity ID, timestamp and redacted metadata.

## Business rules

1. Every booking has a hard two-hour minimum. The client cannot request or quote less than two hours. The server validates this on every quote and booking write.
2. Base service calculation: hourly rate per cleaner × crew size × billable hours. For the minimum booking: hourly rate × crew size × 2.
3. Provider selects own rates, services, add-ons, crew size, zones and availability. Providers can accept or decline requests.
4. Availability blocks are local provider time: morning 06:00–12:00; afternoon 12:00–17:00; evening 17:00–22:00, Monday through Sunday.
5. The platform commission is 15% of the completed booking amount under the provider agreement. Define clearly whether taxes, tips, add-ons, travel fees and processor fees are included/excluded before launch; persist the agreed breakdown in the quote and ledger.
6. Provider's nominal share is 85% before any applicable payment-processing costs, refunds, adjustments or taxes.
7. Completion code is generated with a cryptographically secure random generator, stored only as a hash, bound to one booking, expires, has a limited attempt count and is single-use. The code confirms completion; it is not itself a payment instrument.
8. Payment capture, refunds and connected-account transfers are controlled by verified server-side Stripe webhook events. Never trust browser-submitted payment status.
9. Customer's $5.85 review credit is awarded once per eligible completed booking after a review is submitted, regardless of rating. Disclose the incentive clearly; never condition the credit on positive sentiment.
10. Standard provider requires identity verification. Elite is performance/review based and requires a background check. Premier is credential based with verified professional qualifications. A provider may qualify for Elite, Premier or both. Legally required service-specific licenses remain mandatory.
11. Photo uploads must be private, authorized to booking participants and checked for allowed type/size. Use short-lived signed URLs. Do not expose public buckets.
12. Every sensitive state transition is authorized server-side and recorded in the audit log.

## Booking lifecycle

request_submitted → provider_quote_sent → customer_accepts_quote → payment_authorized → booking_confirmed → service_in_progress → completion_submitted → customer_confirms_code → payment_captured → provider_transfer_released → review_submitted → eligible_credit_issued.

Cancellation, refund, dispute and failed-payment paths must be explicit states with idempotent handlers. A provider must not receive funds solely because a client page claims the job is complete.

## Security and privacy

- Enable row-level security for all customer/provider-owned tables.
- Customer can read their own profiles, requests, bookings, messages, credits and reviews.
- Provider can read only their own business data and booking information shared with that business.
- Admin access is restricted, audited and protected with MFA.
- Validate ownership and role on every server action.
- Rate-limit authentication, booking, messaging, completion-code and upload endpoints.
- Use server-side schema validation, CSRF protections where applicable, secure cookies and strict CORS.
- Keep Stripe secret keys, webhook secrets and Supabase service-role credentials out of browser code and Git.
- Retain only the minimum verification result/reference needed; identity documents are handled by a qualified verification partner.
- Establish privacy, terms, cancellation/refund, provider agreement, review incentive, tax and insurance policies before public paid launch.

## Build and release sequence

1. Connect Supabase and Stripe integrations and complete account authorization.
2. Establish staging and production projects/environments; never use production credentials in preview.
3. Implement schema migrations, row-level security policies and seed-free test fixtures.
4. Implement shared auth, customer/provider roles, profile and provider business onboarding.
5. Implement provider services, pricing, crew, add-ons, zones and availability.
6. Implement customer request submission and private photo uploads.
7. Implement provider request inbox, quotes and customer booking acceptance.
8. Implement Stripe Connect onboarding, payment authorization/capture, commission ledger, refunds and payouts.
9. Implement secure completion codes, reviews, $5.85 credits, notifications and messaging.
10. Implement verification provider integration and Elite/Premier workflows.
11. Run automated security, authorization, pricing, concurrency, webhook idempotency and end-to-end tests.
12. Pilot with invited Spokane providers and customers; enable live transactions only after operational/legal readiness review.

## Release acceptance checklist

- A customer and a provider can register, sign in and use the same marketplace identity across both domains.
- A provider can manage their business profile, service menu, hourly rate per cleaner, crew size, add-ons, zones and weekly time blocks.
- A customer must provide a service description and at least one photo.
- Quotes under two hours are rejected server-side.
- Server computes the amount from provider rate, crew size, duration and applicable add-ons/fees.
- A provider can accept or decline a request; accepted availability is reserved without double booking.
- A customer can authorize payment and receives a booking confirmation.
- Completion code is single-use, booking-specific, expiring and server-validated.
- Stripe webhooks reconcile captures, refunds and transfers idempotently.
- 15% commission and provider share reconcile to the payment ledger.
- Review credit is granted once, regardless of star rating.
- Cross-account data access tests prove customers and providers cannot read other users' private data.
- No test-mode or preview payment flow can trigger real transfers.
- Support, cancellation, refund and dispute workflows are tested before public launch.
