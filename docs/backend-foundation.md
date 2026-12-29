# MopMatch shared marketplace foundation

## Architecture

MopMatch (customer experience) and MopMatchers (provider portal) use one application identity and one PostgreSQL data model. A person may hold both customer and provider roles; roles are stored separately from the account.

The first backend should be a small TypeScript API deployed with the websites on Vercel Functions. PostgreSQL stores marketplace records. Authentication is handled by Better Auth, with the auth user's stable ID linked to `app_users.auth_user_id`. Payment processing is planned through Stripe Connect; card details must never be stored in this database.

## Initial data model

- Accounts and roles: `app_users`, `user_roles`
- Provider profiles, credentials and recognition: `provider_profiles`, `provider_credentials`, `provider_recognition`
- Provider offerings and availability: `services`, `service_addons`, `provider_availability`, `provider_blackout_dates`
- Booking lifecycle and selected add-ons: `bookings`, `booking_addons`
- Payment and payout ledger: `payment_records`, `provider_payouts`
- Customer relationship: `reviews`, `favorite_providers`, `home_cleaning_blueprints`
- Work evidence: `verified_clean_reports`

Elite and Premier recognition are separate rows, so a provider can earn either or both. Standard identity verification is tracked separately. A required trade/service license or qualification must be checked for the specific service before the provider can offer it.

## Marketplace rules to enforce server-side

1. The platform commission is 15% of a completed, paid booking. Calculate it on the server using integer cents, store the fee snapshot on the booking/payment record, and never trust a fee supplied by the browser.
2. Providers set their own service prices and add-ons. Same-day and holiday premiums are provider-controlled and must be shown to the customer before confirmation.
3. A booking is not complete merely because a customer submitted a request. Use explicit states and server-authorized transitions.
4. Only the customer who owns a booking and the assigned provider may access its details. Admin access must be separately authorized and audited.
5. Provider identity, background checks and credential evidence are private. Public profiles expose only approved verification badges and public business information.
6. Store payment processor IDs and financial status only. Use Stripe-hosted/embedded payment collection and Stripe Connect for provider payouts; do not store card numbers or security codes.
7. Photos and report uploads must use private-by-default object storage with scoped, expiring access URLs.

## Build sequence

1. Provision a managed PostgreSQL database and authentication provider.
2. Add environment secrets to Vercel Preview and Production (never commit secrets).
3. Apply `database/schema.sql` as the initial migration.
4. Implement shared sign-up/sign-in and role-aware customer/provider routing.
5. Implement provider profile, services, pricing and availability APIs.
6. Implement customer search, MatchScore, Home Cleaning Blueprint and favorites.
7. Implement booking requests, acceptance, rescheduling, cancellation and completion.
8. Add Stripe Connect onboarding, payment capture, the 15% platform fee and provider payouts.
9. Add reviews, provider recognition, Verified Clean Reports and admin review tools.
10. Test authorization and payment edge cases before connecting production domains.

## Current status

This repository currently contains static preview pages plus the initial PostgreSQL schema. The database has not been provisioned, the schema has not been applied, and no authentication, booking or payment API is live yet. Do not collect real customer/provider information through the preview forms.
