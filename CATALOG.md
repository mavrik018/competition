# Component catalog (compact)

142 components. Search this file for a keyword (`booking`, `login`, `chart`, `ocr`, `chatbot`…). Each card: path · type · readiness · tests · effort, then what it does, when to use it, what it needs, how to wire it, limits, related cards. Full cards with inputs/outputs, edge cases and examples: [docs/CATALOG_DETAILED.md](docs/CATALOG_DETAILED.md) (same numbers). Machine-readable: [COMPONENT_INDEX.json](COMPONENT_INDEX.json).

Readiness: ✅ tested, no setup · 🟡 logic tested, part needs a device · 🔌 needs a backend/keys · 🟡🔌 both. Effort: Low < 15 min, Medium 15–45 min, High > 45 min.

Folders: [Design system](#01-design-system) · [UI elements](#02-ui-elements) · [Feedback (loading, empty, error)](#03-feedback) · [Dialogs and sheets](#04-dialogs-and-sheets) · [Forms and validation](#05-forms) · [Screen templates](#06-screen-templates) · [Navigation, auth gates, roles](#07-navigation) · [State management](#08-state-management) · [Local persistence](#09-persistence) · [Backend (REST, Supabase, auth)](#10-backend) · [Utilities](#11-utilities) · [Device features (camera, QR, OCR, maps…)](#12-common-features) · [Smart features (rule-based, offline)](#13-smart-features) · [AI (LLM, chat, JSON, vision, speech)](#14-ai) · [Server: FastAPI snippets](#backend-snippets) · [Server: Supabase edge function](#supabase)

<a id="01-design-system"></a>
## 01_design_system — Design system

<a id="c1"></a>
### 1. Design tokens
`lib/01_design_system/app_tokens.dart` · Design system · ✅ 1 test · Low  
One spacing, radius, padding, motion and shadow scale shared by every component.  
**Keywords:** spacing, radius, gap, tokens, design system  
**Use:** Every app — use instead of magic numbers for padding, gaps, radii and durations  
**Needs:** Flutter only  
**Wire:** Import app_tokens.dart and use the constants; no setup  
**Limits:** Not a full design-token pipeline (no JSON export to designers)

<a id="c2"></a>
### 2. AppPalette + SemanticColors
`lib/01_design_system/app_palette.dart` · Design system · ✅ 5 tests · Low  
Turns 1–4 brand colours into accessible light and dark colour schemes, plus success / warning / info colours.  
**Keywords:** colors, palette, brand colors, semantic colors, success warning danger  
**Use:** Branding an app quickly; any app that needs dark mode or status colours  
**Needs:** Flutter only  
**Wire:** Pass the palette to AppTheme.build; read status colours with SemanticColors.of(context).success  
**Limits:** Brand colours with poor contrast are not auto-corrected in light mode

<a id="c3"></a>
### 3. AppTypography
`lib/01_design_system/app_typography.dart` · Design system · ✅ 2 tests · Low  
The Apple HIG type ramp mapped onto Material TextTheme roles, plus tabular (fixed-width) digits.  
**Keywords:** fonts, typography, text styles, headings  
**Use:** Consistent text sizes; timers and counters that must not jitter  
**Needs:** Flutter only  
**Wire:** Used by AppTheme; read styles via Theme.of(context).textTheme  
**Limits:** No responsive type scale; relies on the OS text-size setting

<a id="c4"></a>
### 4. AppTheme.build
`lib/01_design_system/app_theme.dart` · Design system · ✅ 2 tests · Low  
A complete Material 3 theme (buttons, inputs, cards, sheets, dialogs, snackbars, navigation bar) from a palette.  
**Keywords:** theme, material 3, light theme, dark theme, ThemeData  
**Use:** The first line of every app  
**Needs:** Flutter only  
**Wire:** MaterialApp(theme: AppTheme.build(p, Brightness.light), darkTheme: AppTheme.build(p, Brightness.dark))  
**Limits:** Opinionated component shapes; override individual component themes with copyWith

<a id="c5"></a>
### 5. ThemeModeController
`lib/01_design_system/theme_mode_controller.dart` · State module · ✅ 6 tests · Low  
A persisted light / dark / system preference as a Riverpod Notifier.  
**Keywords:** dark mode, theme toggle, theme persistence  
**Use:** Any app with a theme switch in settings  
**Needs:** flutter_riverpod, shared_preferences  
**Wire:** themeMode: ref.watch(themeModeProvider) inside a ProviderScope; SettingsChoice<ThemeMode> to change it  
**Limits:** Uses the legacy SharedPreferences API (works everywhere; slated for deprecation upstream)

<a id="02-ui-elements"></a>
## 02_ui_elements — UI elements

<a id="c6"></a>
### 6. Pressable
`lib/02_ui_elements/pressable.dart` · UI component · ✅ 2 tests · Low  
Makes any custom card or row feel tappable: scales to 98% while pressed, optional dim, haptics.  
**Keywords:** tap animation, press effect, scale on tap  
**Use:** Custom cards, tiles and images that act as buttons  
**Needs:** Flutter only  
**Wire:** Wrap the widget; pass onTap  
**Limits:** No ripple by design; use InkWell where Material feedback is expected

<a id="c7"></a>
### 7. PrimaryButton
`lib/02_ui_elements/primary_button.dart` · UI component · ✅ 3 tests · Low  
Full-width call-to-action with loading, destructive, icon and disabled states.  
**Keywords:** button, cta, loading button, submit button  
**Use:** The main action of a screen (Save, Continue, Sign in)  
**Needs:** Flutter only  
**Wire:** Pair isLoading with an ActionController's state  
**Limits:** Single style; use AppButton (#75) for variants and sizes

<a id="c8"></a>
### 8. AppChip
`lib/02_ui_elements/app_chip.dart` · UI component · ✅ 1 test · Low  
Tinted category/filter pill with a selected glow and per-chip colour.  
**Keywords:** chip, tag, pill, filter chip, badge  
**Use:** Categories, tags, quick filters, colour-coded labels  
**Needs:** Flutter only (uses Pressable)  
**Wire:** Use in a Wrap or horizontal list; SearchFilterBar uses it for filters  
**Limits:** No delete affordance (use InputChip for removable tags)

<a id="c9"></a>
### 9. SectionHeader
`lib/02_ui_elements/section_header.dart` · UI component · ✅ 1 test · Low  
Small-caps section title with an optional icon and a "See all" action.  
**Keywords:** section title, header, see all  
**Use:** Grouping content on dashboards and lists  
**Needs:** Flutter only  
**Wire:** Place above a section  
**Limits:** Upper-cases the title (locale-sensitive languages may prefer not to)

<a id="c10"></a>
### 10. SearchField
`lib/02_ui_elements/search_field.dart` · UI component · ✅ 2 tests · Low  
Rounded search input with a clear (×) button that appears only while there is text.  
**Keywords:** search bar, search input, debounce search  
**Use:** Any searchable list  
**Needs:** Flutter only  
**Wire:** Pair with Debouncer (#48) for search-as-you-type  
**Limits:** No suggestions dropdown

<a id="c11"></a>
### 11. RadialGauge
`lib/02_ui_elements/radial_gauge.dart` · Chart · ✅ 2 tests · Low  
Progress ring with a centre label.  
**Keywords:** gauge, progress ring, score dial, percentage  
**Use:** Goals, completion, risk level, scores  
**Needs:** Flutter only  
**Wire:** Drop in with a fraction; put any widget in the centre  
**Limits:** Single value; no segments

<a id="c12"></a>
### 12. Skeletons
`lib/02_ui_elements/skeleton.dart` · Feedback · ✅ 1 test · Low  
Shimmering placeholders shaped like content.  
**Keywords:** skeleton, shimmer, loading placeholder  
**Use:** First load of lists and cards  
**Needs:** Flutter only  
**Wire:** Pass as AsyncValueView(loading:)  
**Limits:** Shapes are generic; a precise skeleton needs custom boxes

<a id="c13"></a>
### 13. FadeSlideIn / Stagger
`lib/02_ui_elements/fade_slide_in.dart` · Animation · ✅ 3 tests · Low  
Fade-and-rise entrance animation, staggered by index.  
**Keywords:** entrance animation, fade in, staggered list  
**Use:** Lists and dashboards appearing for the first time  
**Needs:** Flutter only  
**Wire:** Wrap list items with their index  
**Limits:** Entrance only (no exit animation)

<a id="c14"></a>
### 14. FlipCard
`lib/02_ui_elements/flip_card.dart` · Animation · ✅ 3 tests · Low  
3D front/back flip, controlled declaratively.  
**Keywords:** flashcard, flip card, card flip  
**Use:** Flashcards, reveal answers, card games  
**Needs:** Flutter only  
**Wire:** Hold showBack in state; key each card by id  
**Limits:** Horizontal flip only

<a id="c15"></a>
### 15. SwipeActionTile
`lib/02_ui_elements/swipe_action_tile.dart` · UI component · ✅ 5 tests · Low  
Swipe a row to reveal start/end actions; destructive actions collapse the row first.  
**Keywords:** swipe to delete, swipe actions, dismissible  
**Use:** Lists with delete / complete / archive  
**Needs:** Flutter only  
**Wire:** Wrap list tiles; CrudListScreen uses it for delete  
**Limits:** One action per side

<a id="c16"></a>
### 16. ActivityHeatmap
`lib/02_ui_elements/activity_heatmap.dart` · Chart · ✅ 5 tests · Low  
GitHub-style activity grid for any daily metric.  
**Keywords:** heatmap, contribution graph, activity calendar, streak calendar  
**Use:** Habits, study time, workouts, contributions  
**Needs:** Flutter only  
**Wire:** Aggregate with sumByDay, then pass the map  
**Limits:** Week starts Monday; no horizontal scrolling for very long ranges

<a id="c17"></a>
### 17. SimpleBarChart
`lib/02_ui_elements/simple_bar_chart.dart` · Chart · ✅ 2 tests · Low  
Small bar chart with a target line and a highlighted bar.  
**Keywords:** bar chart, histogram, chart  
**Use:** Weekly totals, goals vs actual  
**Needs:** Flutter only  
**Wire:** Map your data to BarDatum  
**Limits:** No axes, touch tooltips or negative values

<a id="c18"></a>
### 18. SpinWheel
`lib/02_ui_elements/spin_wheel.dart` · UI component · ✅ 3 tests · Low  
Decision / prize wheel with ticks and a settle callback.  
**Keywords:** spin wheel, random picker, prize wheel  
**Use:** "What should we eat?", random pickers, gamified rewards  
**Needs:** Flutter only  
**Wire:** Create a SpinWheelController; call spinRandom(slices.length)  
**Limits:** Equal-size slices only

<a id="c19"></a>
### 19. MarkdownView
`lib/02_ui_elements/markdown_view.dart` · UI component · ✅ 3 tests · Low  
Renders the Markdown subset AI replies and notes use, in the app's theme.  
**Keywords:** markdown, rich text, render markdown, ai response  
**Use:** AI answers, notes, help text  
**Needs:** Flutter only (uses the toolkit's Markdown parser)  
**Wire:** Pass the reply text  
**Limits:** Subset only (no images, nested lists or HTML)

<a id="c75"></a>
### 75. AppButton / SocialSignInButton
`lib/02_ui_elements/app_buttons.dart` · UI component · ✅ 4 tests · Low  
One button for every case — filled, tonal, outlined, text, destructive — in three sizes, with loading; plus "Continue with Apple/Google/email/phone".  
**Keywords:** buttons, google button, social sign in button  
**Use:** Every screen's actions  
**Needs:** Flutter only  
**Wire:** Replace ad-hoc buttons; pair isLoading with ActionController  
**Limits:** Social buttons approximate brand guidelines with theme colours — check Apple/Google rules before a store release

<a id="c76"></a>
### 76. Text inputs
`lib/02_ui_elements/text_inputs.dart` · Form · ✅ 6 tests · Low  
AppTextField (required marker, clear button), PasswordField (show/hide), PinCodeField (OTP boxes), TagInputField (chips with suggestions).  
**Keywords:** text field, input, password field, inputs  
**Use:** Forms, OTP entry, tagging  
**Needs:** Flutter only  
**Wire:** Inside a Form; PinCodeField powers OtpVerificationScreen  
**Limits:** PinCodeField is digits-only

<a id="c77"></a>
### 77. Cards (StatCard, ActionCard, ImageCard)
`lib/02_ui_elements/cards.dart` · UI component · ✅ 2 tests · Low  
KPI card with a coloured change indicator, a call-to-action card and an image card with a placeholder.  
**Keywords:** cards, stat card, kpi card, image card  
**Use:** Dashboards, analytics, menus, catalogues  
**Needs:** Flutter only  
**Wire:** Grid them with ResponsiveGrid; DashboardTemplate takes them as stats  
**Limits:** delta is a fraction — passing 12 shows "+1200%" (this mistake was caught in the showcase)

<a id="c78"></a>
### 78. Animations
`lib/02_ui_elements/animations.dart` · Animation · ✅ 3 tests · Low  
AnimatedCounter (numbers count), SuccessCheckmark (drawn tick), Shake (wrong-input shake + haptic).  
**Keywords:** animations, animated counter, shake  
**Use:** Totals changing, success confirmations, wrong PIN/answer  
**Needs:** Flutter only  
**Wire:** Drop in; trigger Shake from your error handler  
**Limits:** Fixed curves

<a id="c79"></a>
### 79. Charts (SimpleLineChart, Sparkline, DonutChart)
`lib/02_ui_elements/line_chart.dart`, `lib/02_ui_elements/donut_chart.dart` · Chart · ✅ 4 tests · Low  
Dependency-free line chart (with comparison series), sparkline and donut chart with legend.  
**Keywords:** line chart, sparkline, donut chart, pie chart, charts  
**Use:** Trends, this-week-vs-last-week, category breakdowns  
**Needs:** Flutter only  
**Wire:** Feed dailySeries values (#113) or category totals  
**Limits:** No axes, ticks, zoom or touch tooltips — use fl_chart if required

<a id="03-feedback"></a>
## 03_feedback — Feedback (loading, empty, error)

<a id="c20"></a>
### 20. Snackbars
`lib/03_feedback/app_snackbars.dart` · Feedback · ✅ 3 tests · Low  
Consistent success, error (with Retry) and info messages.  
**Keywords:** snackbar, toast, notification message  
**Use:** Confirming saves, reporting failures, undo prompts  
**Needs:** Flutter only  
**Wire:** Call after an action; check context.mounted after awaits  
**Limits:** One message at a time by design

<a id="c21"></a>
### 21. LoadingView / EmptyView / ErrorView
`lib/03_feedback/state_views.dart` · Feedback · ✅ 3 tests · Low  
The three non-happy-path states with one shared layout.  
**Keywords:** loading state, empty state, error state, retry  
**Use:** Every list or detail screen  
**Needs:** Flutter only  
**Wire:** Return from build for each state, or let AsyncValueView pick  
**Limits:** Generic illustrations (icons only)

<a id="c22"></a>
### 22. AsyncValueView
`lib/03_feedback/async_value_view.dart` · Feedback · ✅ 2 tests · Low  
Maps a Riverpod AsyncValue to loading / error / empty / data in one widget.  
**Keywords:** async state, AsyncValue, loading error data  
**Use:** Any provider that loads data  
**Needs:** flutter_riverpod  
**Wire:** AsyncValueView(value: ref.watch(p), onRetry: () => ref.invalidate(p), data: …)  
**Limits:** One layout per state

<a id="c23"></a>
### 23. OfflineBanner
`lib/03_feedback/offline_banner.dart` · Feedback · ✅ 2 tests · Low  
Persistent "you're offline" strip, optionally with the age of cached data.  
**Keywords:** offline banner, no internet, connectivity  
**Use:** Any app that can lose connectivity  
**Needs:** Flutter only  
**Wire:** OfflineBanner(isOnline: ref.watch(isOnlineProvider))  
**Limits:** Display only — it does not detect connectivity itself (see #59)

<a id="c24"></a>
### 24. PendingSyncBanner
`lib/03_feedback/offline_banner.dart` · Feedback · ✅ 3 tests · Low  
"N changes waiting to sync" with a Sync now button.  
**Keywords:** pending sync, unsynced changes, offline queue banner  
**Use:** Offline-first apps with a write queue  
**Needs:** Flutter only  
**Wire:** Feed OfflineQueue.pendingCount / OfflineFirstRepository.pendingCount  
**Limits:** Count only, not which items

<a id="c25"></a>
### 25. StepProgressView
`lib/03_feedback/step_progress.dart` · Feedback · ✅ 3 tests · Low  
Long jobs shown as real steps plus a running clock.  
**Keywords:** stepper, wizard progress, multi-step form  
**Use:** AI generation, uploads, multi-stage processing  
**Needs:** Flutter only  
**Wire:** Advance currentKey from real events  
**Limits:** Linear steps only

<a id="c80"></a>
### 80. runWithLoading / LoadingOverlay / StatusBanner
`lib/03_feedback/loading_overlay.dart` · Feedback · ✅ 4 tests · Low  
A blocking progress dialog that always closes, a local overlay, and inline info/success/warning/error banners.  
**Keywords:** loading overlay, blocking loader, status banner  
**Use:** Long saves, imports, persistent warnings (over budget, offline)  
**Needs:** Flutter only  
**Wire:** await runWithLoading(context, () => repo.save(x))  
**Limits:** Blocking dialog for short actions is heavy — prefer a button's isLoading

<a id="04-dialogs-and-sheets"></a>
## 04_dialogs_and_sheets — Dialogs and sheets

<a id="c26"></a>
### 26. Alerts
`lib/04_dialogs_and_sheets/alerts.dart` · Dialog · ✅ 8 tests · Low  
Themed alert, confirm, message and text-prompt dialogs.  
**Keywords:** alert dialog, confirm dialog, delete confirmation  
**Use:** Confirm destructive actions, quick text input, notices  
**Needs:** Flutter only  
**Wire:** if (await showAppConfirm(context, title: 'Delete?', destructive: true)) delete();  
**Limits:** iOS-style look on every platform

<a id="c27"></a>
### 27. showPickerSheet + SheetGrabber
`lib/04_dialogs_and_sheets/picker_sheet.dart` · Dialog · ✅ 3 tests · Low  
Action-sheet picker that replaces dropdowns and menus.  
**Keywords:** picker sheet, select sheet, bottom sheet list  
**Use:** Sort options, choosing one of a few values, contextual menus  
**Needs:** Flutter only  
**Wire:** Used by SearchFilterBar (sort) and SettingsChoice  
**Limits:** For long lists use a search screen instead

<a id="c81"></a>
### 81. showAppBottomSheet
`lib/04_dialogs_and_sheets/bottom_sheets.dart` · Dialog · ✅ 1 test · Low  
General bottom sheet with title, scrollable body, pinned actions, keyboard insets and a tablet max width.  
**Keywords:** bottom sheet, modal sheet  
**Use:** Forms (add/edit), filters, previews  
**Needs:** Flutter only  
**Wire:** Return a value with Navigator.pop(sheetContext, value)  
**Limits:** Pushes on the root Navigator — a ProviderScope below the Navigator is not visible inside it

<a id="05-forms"></a>
## 05_forms — Forms and validation

<a id="c28"></a>
### 28. FormSection family
`lib/05_forms/form_section.dart` · Form · ✅ 1 test · Low  
Grouped Settings-style rows: sections, rows, value pills and inline text rows.  
**Keywords:** form layout, form section, grouped fields  
**Use:** Settings, profile editing, detail screens  
**Needs:** Flutter only  
**Wire:** Compose rows inside a FormSection  
**Limits:** Visual grouping only; validation lives in your Form

<a id="c29"></a>
### 29. SegmentedControl
`lib/05_forms/segmented_control.dart` · Form · ✅ 1 test · Low  
iOS-style filled segmented switch.  
**Keywords:** segmented control, tabs toggle, switcher  
**Use:** Switching periods (Week/Month), views, modes  
**Needs:** Flutter only  
**Wire:** Hold the selected value in state  
**Limits:** Best with 2–4 short labels

<a id="c30"></a>
### 30. NumberStepper
`lib/05_forms/number_stepper.dart` · Form · ✅ 2 tests · Low  
− / + integer input with bounds and step.  
**Keywords:** number stepper, quantity, plus minus  
**Use:** Servings, quantities, guests, sets/reps  
**Needs:** Flutter only  
**Wire:** Controlled value in state  
**Limits:** Integers only

<a id="c31"></a>
### 31. CalendarGrid / DateField / showDatePickerSheet
`lib/05_forms/calendar_grid.dart` · Form · ✅ 6 tests · Low  
Month-grid date picker as an inline grid, a form row or a sheet; optional event dots.  
**Keywords:** calendar, date picker, date field, month view  
**Use:** Booking dates, due dates, agendas, streak views  
**Needs:** Flutter only (no intl)  
**Wire:** DateField inside forms; CalendarGrid inside AgendaCalendar  
**Limits:** Single date (no range selection)

<a id="c32"></a>
### 32. Validators
`lib/05_forms/validators.dart` · Form · ✅ 8 tests · Low  
Composable form validators.  
**Keywords:** validation, required, email validation, min length  
**Use:** Every form  
**Needs:** Pure Dart  
**Wire:** validator: Validators.compose([Validators.required(), Validators.email()])  
**Limits:** Client-side only — validate on the server too

<a id="c33"></a>
### 33. PasswordChecklist
`lib/05_forms/password_checklist.dart` · Form · ✅ 3 tests · Low  
Live password requirements checklist.  
**Keywords:** password rules, password strength checklist  
**Use:** Sign-up and change-password forms  
**Needs:** Flutter only  
**Wire:** Rebuild with the password field's text  
**Limits:** Strength is rule-based, not entropy-based

<a id="c34"></a>
### 34. ConsentCheckbox
`lib/05_forms/consent_checkbox.dart` · Form · ✅ 2 tests · Low  
"I agree to the Terms and Privacy Policy" checkbox with tappable links.  
**Keywords:** terms checkbox, consent, privacy policy, gdpr  
**Use:** Sign-up, data-collection consent  
**Needs:** Flutter only  
**Wire:** Disable submit until checked  
**Limits:** English sentence template

<a id="c35"></a>
### 35. MarkdownEditingController
`lib/05_forms/markdown_editing_controller.dart` · Form · ✅ 1 test · Low  
TextEditingController that styles Markdown live while typing.  
**Keywords:** markdown editor, notes editor, rich text input  
**Use:** Note editors, journals  
**Needs:** Flutter only  
**Wire:** Pass as a TextField's controller  
**Limits:** Inline styles only (no block layout in the editor)

<a id="c82"></a>
### 82. DynamicForm + FieldSpec
`lib/05_forms/dynamic_form.dart` · Form · ✅ 8 tests · Low  
A whole validated form from a list of field specs or JSON.  
**Keywords:** dynamic form, form builder, json form, crud form  
**Use:** Surveys, registrations, intake and inspection forms, "report an issue"  
**Needs:** Flutter only  
**Wire:** Put it in showAppBottomSheet; map values to your model  
**Limits:** No conditional fields or file fields

<a id="c83"></a>
### 83. Validators: number, phone, url, pattern
`lib/05_forms/validators.dart` · Form · ✅ 5 tests · Low  
Additional validators for numbers with bounds, phone numbers, web addresses and whole-input patterns.  
**Keywords:** phone validation, number validation, url validation  
**Use:** Forms with amounts, contacts, links, codes  
**Needs:** Pure Dart  
**Wire:** Compose with required()  
**Limits:** Phone check is length-based (7–15 digits), not per-country

<a id="c84"></a>
### 84. CalendarGrid event markers
`lib/05_forms/calendar_grid.dart` · Form · ✅ 1 test · Low  
0–3 dots under days that have events, announced as "has events".  
**Keywords:** calendar markers, event dots  
**Use:** Agendas, booking availability, habit calendars  
**Needs:** Flutter only  
**Wire:** Pass a lookup into your events map  
**Limits:** Dots only (no colours per event type)

<a id="c134"></a>
### 134. Time slots (generateDaySlots / TimeSlotPicker)
`lib/05_forms/time_slot_picker.dart` · Form component · ✅ 4 tests · Low  
Generates a day's bookable slots (opening hours, slot length, booked ranges, breaks, lead time) and shows them as selectable chips.  
**Keywords:** booking, appointment, reservation, schedule, time slot, availability, calendar booking, clinic, salon, double booking  
**Use:** Appointment, reservation and class-booking flows  
**Needs:** Flutter only  
**Wire:** booked = existing appointments as (start, end) records; after selection re-check on the server (two users can pick the same slot)  
**Limits:** Local time only (no time-zone conversion); server must prevent double booking (unique constraint)  
**Related:** 31 CalendarGrid / DateField, 117 Smart Scheduling, 135 DateRules, 82 DynamicForm

<a id="c135"></a>
### 135. DateRules + extra validators
`lib/05_forms/validators.dart` · Validation · ✅ 4 tests · Low  
Date checks (not in past/future, within range, end after start, minimum age, time not passed) and text validators for strong passwords, names, allowed values, OTP digits and conditional rules.  
**Keywords:** validation, date validation, age check, date range, end date, password strength, name validation, otp, pin, conditional validation  
**Use:** Sign-up, booking, expense and event forms  
**Needs:** Pure Dart  
**Wire:** DateFieldSpec(validator: DateRules.notInPast); TextFormField(validator: Validators.compose([...]))  
**Limits:** English default messages (pass your own)  
**Related:** 32 Validators, 83 Validators number/phone/url, 82 DynamicForm, 33 PasswordChecklist

<a id="06-screen-templates"></a>
## 06_screen_templates — Screen templates

<a id="c36"></a>
### 36. OnboardingPager
`lib/06_screen_templates/onboarding_pager.dart` · Screen template · ✅ 2 tests · Low  
First-run walkthrough with Skip, Next and Get started.  
**Keywords:** onboarding, intro screens, walkthrough  
**Use:** Explaining the app's value before sign-in  
**Needs:** Flutter only  
**Wire:** Persist "done" in onFinish (PrefsStore) and route with guardRedirect  
**Limits:** Swipe/next only; no video

<a id="c37"></a>
### 37. AuthFormScreen
`lib/06_screen_templates/auth_form_screen.dart` · Screen template · ✅ 5 tests · Low  
Complete sign-in / sign-up screen with validation, errors, loading and social buttons.  
**Keywords:** login screen, sign up screen, auth form, register  
**Use:** Any app with accounts  
**Needs:** Flutter only  
**Wire:** Pair with ActionController (#45) and AuthService (#55) — or a fake for demos  
**Limits:** Email/password layout; OTP is a separate screen (#86)

<a id="c38"></a>
### 38. MaxWidthFrame + responsive helpers
`lib/06_screen_templates/responsive_frame.dart` · Screen template · ✅ 3 tests · Low  
Caps content width on tablets/desktop and offers simple responsive helpers.  
**Keywords:** responsive, max width, tablet, web layout  
**Use:** Forms and reading screens on wide displays  
**Needs:** Flutter only  
**Wire:** Wrap a screen body  
**Limits:** Use ResponsiveBuilder (#85) for real multi-layout screens

<a id="c85"></a>
### 85. Responsive layout
`lib/06_screen_templates/responsive_layout.dart` · Screen template · ✅ 4 tests · Low  
Width classes (compact < 600, medium < 840, expanded), a builder that picks a layout, and an equal-width grid.  
**Keywords:** responsive layout, breakpoints, adaptive  
**Use:** Apps judged on tablets, desktop or the web  
**Needs:** Flutter only  
**Wire:** Wrap a screen body; grid stat cards  
**Limits:** Two or three layouts, not fluid typography

<a id="c86"></a>
### 86. OtpVerificationScreen
`lib/06_screen_templates/otp_screen.dart` · Screen template · ✅ 1 test · Low  
Enter a code sent by email/SMS, with shake on error and a resend cooldown.  
**Keywords:** otp screen, verification code, pin entry  
**Use:** Sign-up verification, 2FA, passwordless sign-in  
**Needs:** Flutter only  
**Wire:** onVerify: (code) => auth.verifyOtp(...)  
**Limits:** Sending the code is the backend's job

<a id="c87"></a>
### 87. DashboardTemplate
`lib/06_screen_templates/dashboard_template.dart` · Screen template · ✅ 1 test · Low  
Home screen: greeting, responsive stats grid, highlight card, sections and pull-to-refresh.  
**Keywords:** dashboard, home screen, kpis, overview  
**Use:** The first tab of most apps  
**Needs:** Flutter only  
**Wire:** Compute stats from your providers; put rankByPriority's top item in highlight  
**Limits:** Fixed section order

<a id="c88"></a>
### 88. CrudListScreen + SearchFilterBar
`lib/06_screen_templates/crud_list_screen.dart`, `lib/06_screen_templates/search_filter_bar.dart` · Screen template · ✅ 4 tests · Low  
A full "list of my things": search, filter chips, sort sheet, add button, swipe-delete with Undo, and loading/empty/no-match/error states.  
**Keywords:** crud list, search filter, list screen, admin list  
**Use:** Tasks, expenses, inventory, contacts, bookings — most CRUD screens  
**Needs:** flutter_riverpod (AsyncValue)  
**Wire:** items: ref.watch(crudProvider); onDelete/onRestore → CrudController  
**Limits:** Loads the whole list; one swipe action

<a id="c89"></a>
### 89. ListDetailScaffold
`lib/06_screen_templates/list_detail_scaffold.dart` · Screen template · ✅ 2 tests · Low  
Master–detail: pushes a detail page on phones, shows both panes side by side from 840 px.  
**Keywords:** master detail, list detail, two pane  
**Use:** Messages, notes, products, matches, any browse-then-read flow  
**Needs:** Flutter only  
**Wire:** Call open() from the tile's onTap  
**Limits:** The detail page on phones is pushed on the root Navigator (keep ProviderScope above MaterialApp)

<a id="c90"></a>
### 90. AgendaCalendar
`lib/06_screen_templates/agenda_calendar.dart` · Screen template · ✅ 1 test · Low  
Month grid with event dots plus the selected day's events sorted by time.  
**Keywords:** agenda, schedule view, events calendar  
**Use:** Bookings, schedules, study plans, events  
**Needs:** Flutter only  
**Wire:** Feed events; show placed tasks from scheduleTasks (#117)  
**Limits:** Month view only (no week/day timeline)

<a id="c91"></a>
### 91. AnalyticsTemplate
`lib/06_screen_templates/analytics_template.dart` · Screen template · ✅ 1 test · Low  
Stats screen with a period switcher, KPIs, trend line with comparison, breakdown donut and insight cards.  
**Keywords:** analytics, reports, statistics screen  
**Use:** Spending, study, fitness, sales analytics  
**Needs:** Flutter only  
**Wire:** Build snapshots with trends.dart / insights.dart  
**Limits:** No custom app-bar actions (compose your own Scaffold for export buttons, as the expense mini-app does)

<a id="c92"></a>
### 92. ProfileTemplate
`lib/06_screen_templates/profile_template.dart` · Screen template · ✅ 2 tests · Low  
Profile screen: avatar (image or initials), stats row, edit button and free sections.  
**Keywords:** profile screen, user profile, account  
**Use:** User, pet, team or organisation profiles  
**Needs:** Flutter only  
**Wire:** Put XpProgressBar / BadgeGrid in sections  
**Limits:** Single header layout

<a id="c93"></a>
### 93. SettingsTemplate
`lib/06_screen_templates/settings_template.dart` · Screen template · ✅ 1 test · Low  
Settings screen from typed items: toggles, choices (picker sheet), links and destructive actions.  
**Keywords:** settings screen, preferences  
**Use:** Every app's settings  
**Needs:** Flutter only  
**Wire:** SettingsChoice<ThemeMode> with themeModeProvider  
**Limits:** Flat groups (no nested pages)

<a id="07-navigation"></a>
## 07_navigation — Navigation, auth gates, roles

<a id="c39"></a>
### 39. TabShell
`lib/07_navigation/tab_shell.dart` · Navigation · ✅ 3 tests · Low  
Bottom-tab frame that keeps each tab's state; switches to a NavigationRail on wide screens.  
**Keywords:** bottom navigation, tabs, app shell  
**Use:** The main shell of most apps (3–5 top-level sections)  
**Needs:** Flutter only  
**Wire:** Use as MaterialApp.home (or inside SessionGate's ready state)  
**Limits:** No per-tab navigation stacks (use go_router's StatefulShellRoute for that)

<a id="c40"></a>
### 40. SessionGate / SessionController
`lib/07_navigation/session_gate.dart` · Navigation · ✅ 8 tests · Medium  
Top-level screen state machine: loading / signed out / needs setup / ready / check failed.  
**Keywords:** auth gate, session, logged in redirect, splash  
**Use:** Apps with sign-in and a profile-setup step  
**Needs:** flutter_riverpod  
**Wire:** Use as MaterialApp.home; feed auth events from your backend  
**Limits:** Needs a source of auth events (Supabase, Firebase or a fake)

<a id="c41"></a>
### 41. DeepLinkQueue
`lib/07_navigation/deep_link_queue.dart` · Navigation · ✅ 2 tests · Low  
Holds deep links (notification taps, links) until the app is ready to open them.  
**Keywords:** deep link, notification tap, pending navigation  
**Use:** Notification taps on cold start, links before sign-in completes  
**Needs:** Pure Dart  
**Wire:** Route ReminderScheduler taps through it; flush when the session becomes ready  
**Limits:** In-memory (not persisted across process death)

<a id="c42"></a>
### 42. guardRedirect / RouterRefresh
`lib/07_navigation/router_guard.dart` · Navigation · ✅ 5 tests · Medium  
Route-guard rules as a pure function, plus a Listenable that re-runs redirects when providers change.  
**Keywords:** route guard, redirect, go_router auth, protected routes  
**Use:** go_router apps with sign-in, onboarding and public pages  
**Needs:** flutter_riverpod (RouterRefresh); go_router is NOT a toolkit dependency  
**Wire:** GoRouter(refreshListenable: RouterRefresh(ref, [sessionProvider]), redirect: (c, s) => guardRedirect(...))  
**Limits:** Client-side UX only — authorization must be enforced on the server

<a id="c43"></a>
### 43. Fade-through transition + UnfocusOnNavigate
`lib/07_navigation/page_transitions.dart` · Navigation · ✅ 1 test · Low  
A calm page transition theme, and an observer that dismisses the keyboard on navigation.  
**Keywords:** page transition, fade through, dismiss keyboard  
**Use:** Every app  
**Needs:** Flutter only  
**Wire:** AppTheme.build(pageTransitionsTheme: fadeThroughTransitions); MaterialApp(navigatorObservers: [UnfocusOnNavigate()])  
**Limits:** One transition style

<a id="c44"></a>
### 44. UserProviderScope
`lib/07_navigation/user_provider_scope.dart` · State module · ✅ 1 test · Medium  
A fresh Riverpod ProviderScope per signed-in account.  
**Keywords:** per-user state, user scope, logout reset  
**Use:** Apps where several accounts can use one device  
**Needs:** flutter_riverpod  
**Wire:** Wrap the app in main() instead of a plain ProviderScope  
**Limits:** All provider state resets on account switch (by design)

<a id="c94"></a>
### 94. TabShell navigation rail
`lib/07_navigation/tab_shell.dart` · Navigation · ✅ 1 test · Low  
TabShell switches its bottom bar to a NavigationRail at 840 px and wider.  
**Keywords:** navigation rail, desktop nav, tablet nav  
**Use:** Apps run on tablets, desktop or the web  
**Needs:** Flutter only  
**Wire:** Nothing extra — on by default  
**Limits:** Rail is not extended (icons + labels only)

<a id="c132"></a>
### 132. RolePolicy / RoleGate / roleRedirect
`lib/07_navigation/role_access.dart` · Navigation · ✅ 3 tests · Low  
Role-based access: a role → permissions map with wildcards, a widget that shows content only to allowed roles, and a go_router redirect by path prefix.  
**Keywords:** rbac, roles, permissions, admin panel, doctor patient, staff only, authorization, access denied, guard routes  
**Use:** Admin/staff/customer apps, doctor/patient, organiser/attendee  
**Needs:** Flutter only  
**Wire:** role from AuthSession.role (or a profiles table); combine roleRedirect with guardRedirect in GoRouter.redirect  
**Limits:** Client-side only; permissions are strings you define  
**Related:** 130 TokenAuthService (currentRole), 42 guardRedirect, 40 SessionGate

<a id="08-state-management"></a>
## 08_state_management — State management

<a id="c45"></a>
### 45. ActionController
`lib/08_state_management/action_controller.dart` · State module · ✅ 3 tests · Low  
Runs one user-triggered async action and exposes loading / error state, ignoring double taps.  
**Keywords:** submit action, loading state, double tap prevention, async action  
**Use:** Sign in, save, delete, submit — any button that calls the network  
**Needs:** flutter_riverpod  
**Wire:** One NotifierProvider.autoDispose per action; watch it for isLoading / hasError  
**Limits:** One action at a time per provider (declare one provider per action)

<a id="c46"></a>
### 46. PaginationController
`lib/08_state_management/pagination_controller.dart` · State module · ✅ 4 tests · Medium  
Cursor-based infinite list state with load-more, refresh and error retry.  
**Keywords:** pagination, infinite scroll, load more  
**Use:** Feeds, search results, long server lists  
**Needs:** flutter_riverpod  
**Wire:** Call loadMore when the last row builds  
**Limits:** Cursor-based only (offset paging needs a small adapter)

<a id="c47"></a>
### 47. CountdownController
`lib/08_state_management/countdown_controller.dart` · State module · ✅ 3 tests · Low  
Suspend-proof countdown based on a deadline, not on counting ticks.  
**Keywords:** countdown, timer, otp resend timer  
**Use:** Timers, OTP resend cooldowns, quizzes, workouts  
**Needs:** Flutter only  
**Wire:** ListenableBuilder(listenable: countdown, builder: …)  
**Limits:** Foreground only — use ReminderScheduler for a notification when backgrounded

<a id="c48"></a>
### 48. Debouncer
`lib/08_state_management/debouncer.dart` · State module · ✅ 3 tests · Low  
Delays an action until input has been quiet for a moment.  
**Keywords:** debounce, throttle, search delay  
**Use:** Search-as-you-type, autosave  
**Needs:** Pure Dart  
**Wire:** Call run from onChanged; dispose in State.dispose  
**Limits:** Leading-edge debounce not supported

<a id="c95"></a>
### 95. CrudController
`lib/08_state_management/crud_controller.dart` · State module · ✅ 8 tests · Low  
AsyncNotifier for any list over any Repository: load, optimistic save, delete with undo, reload — and it follows repository.watchAll(), so server-assigned ids, synced pulls and writes made elsewhere show up without reload().  
**Keywords:** crud state, list controller, create update delete  
**Use:** Every CRUD feature  
**Needs:** flutter_riverpod  
**Wire:** AsyncNotifierProvider<CrudController<T>, List<T>>(() => CrudController(...))  
**Limits:** Whole-list state (fine for thousands, not millions). With SupabaseRepository, watching uses Realtime (first snapshot only if Realtime is off); watch: false restores load-once behaviour

<a id="c96"></a>
### 96. ListQuery / applyListQuery
`lib/08_state_management/list_query.dart` · State module · ✅ 4 tests · Low  
Search + filter + sort for any list as one immutable value and one pure function.  
**Keywords:** search, filter, sort, query  
**Use:** Any searchable/filterable list  
**Needs:** Pure Dart  
**Wire:** CrudListScreen uses it; call directly for custom lists  
**Limits:** In-memory (server-side search needed for huge data)

<a id="09-persistence"></a>
## 09_persistence — Local persistence

<a id="c49"></a>
### 49. PrefsStore
`lib/09_persistence/prefs_store.dart` · Persistence module · ✅ 3 tests · Low  
Typed SharedPreferences keys with defaults, plus JSON values.  
**Keywords:** shared preferences, key value storage, settings storage  
**Use:** Settings, flags, small JSON blobs (onboarding done, profile cache)  
**Needs:** shared_preferences, flutter_riverpod  
**Wire:** Override prefsStoreProvider in main with PrefsStore(await SharedPreferences.getInstance())  
**Limits:** Not for critical or large data (shared_preferences docs)

<a id="c50"></a>
### 50. generateLocalId
`lib/09_persistence/local_id.dart` · Utility · ✅ 1 test · Low  
Client-side UUID v4.  
**Keywords:** uuid, local id, unique id  
**Use:** Creating records offline; ids before the server sees them  
**Needs:** Pure Dart  
**Wire:** Use as the id of new models  
**Limits:** Not cryptographically audited (uses Random.secure by default)

<a id="c51"></a>
### 51. OfflineQueue
`lib/09_persistence/offline_queue.dart` · Persistence module · 🟡 7 tests · Medium  
Durable SQLite queue of writes made offline, replayed in order with backoff.  
**Keywords:** offline queue, retry later, sync queue  
**Use:** Offline-first apps; any write that must eventually reach a server  
**Needs:** sqflite  
**Wire:** Drain on reconnect; used by OfflineFirstRepository (#124)  
**Limits:** Not available on the web (logic tested on desktop SQLite (sqflite_common_ffi); sqflite does not run on the web)

<a id="c52"></a>
### 52. JsonCache
`lib/09_persistence/json_cache.dart` · Persistence module · 🟡 4 tests · Medium  
Offline read cache of JSON collections and items, with the time of the last sync.  
**Keywords:** cache, json cache, offline cache, ttl  
**Use:** Showing the last known data when offline  
**Needs:** sqflite  
**Wire:** Try network → save → on failure load the cache (rethrow if never synced)  
**Limits:** Not available on the web (tested on desktop SQLite; not on the web)

<a id="c97"></a>
### 97. Repository<T> + InMemoryRepository + SqfliteRepository
`lib/09_persistence/repository.dart`, `lib/09_persistence/sqflite_repository.dart` · Persistence module · 🟡 2 tests · Low  
One CRUD interface (getAll, getById, watchAll, save = upsert, delete) with in-memory and SQLite implementations.  
**Keywords:** repository, sqlite, local database, offline storage  
**Use:** Every feature that stores records  
**Needs:** repository.dart: none · sqflite_repository.dart: sqflite  
**Wire:** Choose the implementation in one Provider<Repository<T>>; screens never change  
**Limits:** JSON rows are not queryable by field in SQL (SQLite tested on desktop via sqflite_common_ffi; sqflite does not support the web)

<a id="c129"></a>
### 129. PrefsRepository
`lib/09_persistence/prefs_repository.dart` · Persistence module · ✅ 3 tests · Low  
Repository<T> stored as one JSON list in shared preferences — real persistence on every platform, including the web, with zero setup.  
**Keywords:** local storage, prefs repository, simple persistence, no database  
**Use:** Prototypes and small collections (to-dos, favourites, logs) that must survive restarts, especially on the web  
**Needs:** shared_preferences  
**Wire:** Default storage in the starter template; swap to SqfliteRepository/SupabaseRepository in one provider  
**Limits:** Small data only — rewrites the whole list per save, and shared_preferences "must not be used for storing critical data"

<a id="c133"></a>
### 133. FavoritesController / FavoriteButton
`lib/09_persistence/favorites.dart` · Persistence · ✅ 4 tests · Low  
A persisted set of favourite ids (bookmarks, saved items) with an instant-update toggle and an accessible heart button.  
**Keywords:** favorites, favourites, bookmarks, saved items, wishlist, like, heart, starred  
**Use:** Saving events, recipes, doctors, products  
**Needs:** flutter_riverpod, shared_preferences  
**Wire:** final favoritesProvider = NotifierProvider<FavoritesController, Set<String>>(FavoritesController.new);  
**Limits:** Device-local; sync to a backend yourself if needed  
**Related:** 49 PrefsStore, 129 PrefsRepository

<a id="10-backend"></a>
## 10_backend — Backend (REST, Supabase, auth)

<a id="c53"></a>
### 53. Supabase bootstrap
`lib/10_backend/supabase_bootstrap.dart` · Backend integration · 🟡🔌 1 test · Medium  
Initialises Supabase from --dart-define values and exposes client, auth-state and current-user providers.  
**Keywords:** supabase setup, supabase init, dart-define  
**Use:** Any app using Supabase  
**Needs:** supabase_flutter, flutter_riverpod  
**Wire:** await initializeSupabase() in main; show a "can't connect" screen on error  
**Limits:** Initialisation against a live project is not unit-tested (only the unconfigured path is tested; needs a Supabase project and --dart-define values)

<a id="c54"></a>
### 54. AppException
`lib/10_backend/app_exception.dart` · Backend integration · ✅ 9 tests · Low  
Turns any backend error into a user-safe message plus a kind (offline, auth, validation, permission, quota…).  
**Keywords:** error handling, user-friendly errors, exception mapping  
**Use:** Every catch block that shows something to the user  
**Needs:** None (Supabase and ApiClient errors are mapped by translators registered from their own files)  
**Wire:** catch (e) { context.showError(AppException.from(e).message); }  
**Limits:** English messages

<a id="c55"></a>
### 55. AuthService
`lib/10_backend/auth_service.dart` · Backend integration · 🟡🔌 3 tests · High  
Email/password, OAuth, native Sign in with Apple, OTP, password reset, sign-out and account deletion over Supabase Auth.  
**Keywords:** supabase auth, google sign in, apple sign in, magic link, oauth  
**Use:** Apps with real accounts  
**Needs:** supabase_flutter, sign_in_with_apple, crypto  
**Wire:** Call from ActionController.run; configure providers in the Supabase dashboard  
**Limits:** Flows are verified only against a live project (only nonce/hash helpers are unit-tested; flows need a Supabase project, redirect URLs and Apple/Google setup)

<a id="c56"></a>
### 56. EdgeFunctionClient
`lib/10_backend/edge_function_client.dart` · Backend integration · 🟡🔌 6 tests · Medium  
Typed calls to Supabase Edge Functions that return an {ok, data} / {ok:false, error} envelope.  
**Keywords:** edge function, supabase function, server call  
**Use:** AI calls, payments, anything with a server-held secret  
**Needs:** supabase_flutter  
**Wire:** EdgeFunctionClient.supabase(Supabase.instance.client)  
**Limits:** Envelope format is a convention your functions must follow (parsing and errors tested with a fake invoker; needs deployed functions)

<a id="c57"></a>
### 57. StorageUploader + SignedUrlCache
`lib/10_backend/storage_uploader.dart` · Backend integration · 🟡🔌 5 tests · Medium  
Retried, cancellable uploads to Supabase Storage and cached signed URLs.  
**Keywords:** file upload, image upload, storage, signed url, avatar upload  
**Use:** Profile photos, attachments, receipts  
**Needs:** supabase_flutter  
**Wire:** Upload after FileRules.check; store only the path in your table  
**Limits:** No image compression (caller's choice) (retry/cancel logic tested with fakes; needs a Storage bucket and RLS policies)

<a id="c58"></a>
### 58. PresenceRoom
`lib/10_backend/realtime_presence.dart` · Real-time module · 🟡🔌 1 test · Medium  
Who is online in a room, via Supabase Realtime presence.  
**Keywords:** presence, who is online, realtime users  
**Use:** "Partner is online", live classrooms, multiplayer lobbies  
**Needs:** supabase_flutter  
**Wire:** join on screen open; rejoin when connectivity returns  
**Limits:** The channel itself is not unit-tested (only payload parsing is tested; needs Supabase Realtime (and a policy for private channels))

<a id="c59"></a>
### 59. Connectivity
`lib/10_backend/connectivity.dart` · Backend integration · 🟡 1 test · Low  
Online / offline state as Riverpod providers.  
**Keywords:** connectivity, network status, online offline  
**Use:** Offline banners, triggering sync on reconnect  
**Needs:** connectivity_plus, flutter_riverpod  
**Wire:** ref.watch(isOnlineProvider); ref.listen to trigger sync  
**Limits:** Detects network interfaces, not actual reachability (mapping tested; the plugin stream needs a device)

<a id="c60"></a>
### 60. PurchasesGateway
`lib/10_backend/purchases_gateway.dart` · Backend integration · 🟡🔌 1 test · High  
RevenueCat in-app purchases behind a testable interface.  
**Keywords:** in-app purchase, subscription, revenuecat, paywall  
**Use:** Subscriptions and paywalls  
**Needs:** purchases_flutter  
**Wire:** Override purchasesGatewayProvider; keys from your RevenueCat project  
**Limits:** Paywall UI not included (id mapping tested; store calls need RevenueCat and store products)

<a id="c98"></a>
### 98. ApiClient
`lib/10_backend/api_client.dart` · Backend integration · ✅ 10 tests · Low  
JSON REST client with timeouts, typed errors and safe retries.  
**Keywords:** http client, rest api, fetch, retry, fastapi  
**Use:** Any public or sponsor API (weather, maps data, open data)  
**Needs:** http  
**Wire:** Wrap it in a repository; map JSON to models  
**Limits:** JSON only; no caching (pair with JsonCache)

<a id="c99"></a>
### 99. SupabaseRepository
`lib/10_backend/supabase_repository.dart` · Backend integration · 🔌 no Flutter tests · Medium  
Repository<T> over a Supabase table, with live updates through .stream().  
**Keywords:** supabase crud, supabase table, postgres  
**Use:** Multi-user or cross-device data  
**Needs:** supabase_flutter  
**Wire:** Table with an id primary key, RLS policies (user_id = auth.uid()), Realtime enabled for watchAll  
**Limits:** No offline support on its own (wrap with OfflineFirstRepository) (not unit-tested; needs a Supabase project, a table and RLS policies)

<a id="c130"></a>
### 130. TokenAuthService (REST / JWT auth)
`lib/10_backend/token_auth.dart` · Backend service · ✅ 13 tests · Low  
Email/password sign-in, sign-up and sign-out against your own REST backend (FastAPI OAuth2 form login or JSON), with the JWT session persisted, expiry detection, single-flight refresh and 401 → signed out.  
**Keywords:** login, sign in, register, signup, logout, jwt, bearer token, session, refresh token, fastapi auth, oauth2 password, remember me, expired session  
**Use:** Any app whose backend is not Supabase (FastAPI, Express, Django, a provided API)  
**Needs:** shared_preferences (PrefsTokenStore; swap for flutter_secure_storage via TokenStore), ApiClient (http)  
**Wire:** ApiClient(authToken: () => auth.accessToken(), onUnauthorized: auth.handleUnauthorized); await auth.restore() before runApp; SessionSource(userIds: auth.userIds, currentUserId: () => auth.currentUserId)  
**Limits:** JWT signature is not verified client-side (server's job); PrefsTokenStore is plain shared preferences  
**Related:** 98 ApiClient, 40 SessionGate, 37 AuthFormScreen, 131 RestRepository, 132 RolePolicy

<a id="c131"></a>
### 131. RestRepository
`lib/10_backend/rest_repository.dart` · Backend data · ✅ 5 tests · Low  
The generic Repository<T> over a REST collection, so CrudController, CrudListScreen and OfflineFirstRepository work unchanged against your own API.  
**Keywords:** rest api, crud, http repository, fastapi crud, list endpoint, json api, backend table, get put post delete  
**Use:** CRUD screens backed by a REST API  
**Needs:** ApiClient (http)  
**Wire:** Provide it where an InMemoryRepository was; CrudController reload() refreshes from the server  
**Limits:** No server push (call getAll to refresh); no pagination parameters beyond `query`  
**Related:** 98 ApiClient, 95 CrudController, 88 CrudListScreen, 97 Repository, 124 Offline-First Repository

<a id="11-utilities"></a>
## 11_utilities — Utilities

<a id="c61"></a>
### 61. Date utilities
`lib/11_utilities/date_utils.dart` · Utility · ✅ 8 tests · Low  
DST-safe date maths and human labels without intl.  
**Keywords:** date formatting, relative time, time ago, date helpers  
**Use:** Due dates, agendas, "2 hours ago", week numbers  
**Needs:** Pure Dart  
**Wire:** Import and call  
**Limits:** English labels

<a id="c62"></a>
### 62. Number formatting
`lib/11_utilities/number_format.dart` · Utility · ✅ 2 tests · Low  
Display helpers for quantities, compact numbers, bytes and durations.  
**Keywords:** currency, number format, compact numbers, money  
**Use:** Stats, file sizes, timers  
**Needs:** Pure Dart  
**Wire:** Import and call  
**Limits:** Not locale-aware (use intl for currencies)

<a id="c63"></a>
### 63. Markdown parser
`lib/11_utilities/markdown_parser.dart` · Utility · ✅ 5 tests · Low  
Parses the Markdown subset AI and notes use into blocks and inline spans.  
**Keywords:** markdown parser  
**Use:** Rendering, exporting or editing Markdown  
**Needs:** Pure Dart  
**Wire:** Used by MarkdownView and MarkdownEditingController  
**Limits:** Subset only; `_underline_` intentionally not parsed (breaks snake_case)

<a id="c64"></a>
### 64. Geo distance
`lib/11_utilities/geo.dart` · Utility · ✅ 1 test · Low  
Haversine distance and friendly distance labels.  
**Keywords:** distance, haversine, km, nearby  
**Use:** Nearby places, delivery radius, matching by distance  
**Needs:** Pure Dart  
**Wire:** Import and call; GeoPoint (#104) wraps it  
**Limits:** Great-circle distance, not travel distance

<a id="c65"></a>
### 65. Spaced repetition (SM-2)
`lib/11_utilities/spaced_repetition.dart` · Algorithm module · ✅ 3 tests · Low  
SM-2 scheduling for flashcards.  
**Keywords:** spaced repetition, flashcards, sm-2, study  
**Use:** Language learning, revision, any memorisation app  
**Needs:** Pure Dart  
**Wire:** Store ReviewState JSON per card; call review after each answer  
**Limits:** SM-2 (not FSRS)

<a id="c66"></a>
### 66. Streaks
`lib/11_utilities/streak.dart` · Algorithm module · ✅ 3 tests · Low  
Daily streak rules separated from storage.  
**Keywords:** streak, daily streak, habit  
**Use:** Habits, study, fitness apps  
**Needs:** Pure Dart  
**Wire:** Feed the days with activity  
**Limits:** Calendar days in local time

<a id="c67"></a>
### 67. scaleQuantity
`lib/11_utilities/quantity_scaler.dart` · Utility · ✅ 1 test · Low  
Scales free-text recipe amounts ("1 1/2 cups") by a factor.  
**Keywords:** recipe scaling, servings, quantity  
**Use:** Recipe servings, ingredient lists  
**Needs:** Pure Dart  
**Wire:** Apply to each ingredient line  
**Limits:** English units and fractions

<a id="c68"></a>
### 68. Health calculator
`lib/11_utilities/health_calc.dart` · Algorithm module · ✅ 3 tests · Low  
BMR (Mifflin-St Jeor), daily energy target, macros and BMI.  
**Keywords:** bmi, health, calories, bmr  
**Use:** Fitness and nutrition apps  
**Needs:** Pure Dart  
**Wire:** Feed profile values  
**Limits:** Population estimates, not medical advice

<a id="c69"></a>
### 69. Collection utilities
`lib/11_utilities/collection_utils.dart` · Utility · ✅ 2 tests · Low  
reorder (ReorderableListView-aware), groupBy, distinctBy.  
**Keywords:** group by, sum by, collection helpers  
**Use:** Drag-to-reorder lists, grouping by date or category  
**Needs:** Pure Dart  
**Wire:** Call from onReorder  
**Limits:** In-memory only

<a id="c70"></a>
### 70. AppLogger
`lib/11_utilities/app_logger.dart` · Utility · ✅ 1 test · Low  
Levelled, tagged logging with an optional sink.  
**Keywords:** logging, debug log, logger  
**Use:** Debugging, sending errors to a crash reporter  
**Needs:** Flutter only  
**Wire:** Create one per feature tag  
**Limits:** No remote backend included

<a id="12-common-features"></a>
## 12_common_features — Device features (camera, QR, OCR, maps…)

<a id="c71"></a>
### 71. ReminderScheduler
`lib/12_common_features/reminder_scheduler.dart` · Device feature · 🟡🔌 3 tests · High  
Local notifications: one-off and daily reminders with tap routing.  
**Keywords:** reminders, local notifications, scheduled notification  
**Use:** Habit, medication, study and deadline reminders  
**Needs:** flutter_local_notifications, timezone, flutter_timezone  
**Wire:** Android: core library desugaring in android/app/build.gradle.kts (tool/create_app.dart adds it); route taps through DeepLinkQueue  
**Limits:** Exact alarms on Android need extra permission for precise timing (ids, zones and next-occurrence maths tested; delivery needs a device, permission and Android desugaring)

<a id="c72"></a>
### 72. Permission helper
`lib/12_common_features/permission_helper.dart` · Device feature · 🟡🔌 1 test · Low  
Permission request with a three-way outcome: granted, denied, blocked.  
**Keywords:** permissions, camera permission, location permission, settings redirect  
**Use:** Camera, location, notifications, microphone  
**Needs:** permission_handler  
**Wire:** Show a "Open Settings" button when blocked  
**Limits:** Platform prompts are not unit-testable (status mapping tested; prompts need a device and platform usage strings)

<a id="c73"></a>
### 73. PomodoroController
`lib/12_common_features/pomodoro_controller.dart` · Algorithm module · ✅ 3 tests · Low  
Focus / short break / long break cycles on top of the suspend-proof countdown.  
**Keywords:** pomodoro, focus timer, study timer  
**Use:** Study and productivity apps  
**Needs:** Flutter only  
**Wire:** ListenableBuilder over the controller  
**Limits:** Foreground timing (pair with reminders for background alerts)

<a id="c74"></a>
### 74. QuizSession
`lib/12_common_features/quiz_session.dart` · Algorithm module · ✅ 4 tests · Low  
Resumable multiple-choice quiz state with stable shuffling and scoring.  
**Keywords:** quiz, mcq, score, questions  
**Use:** Quizzes, trivia, exam practice  
**Needs:** Pure Dart  
**Wire:** Persist toJson to resume later  
**Limits:** Single-answer questions

<a id="c100"></a>
### 100. FileRules / sniffFileType
`lib/12_common_features/file_rules.dart` · Device feature · ✅ 2 tests · Low  
Checks a file's size, extension and actual content before upload.  
**Keywords:** file validation, file size, file type, mime  
**Use:** Avatar uploads, receipts, documents, any user file  
**Needs:** Pure Dart  
**Wire:** Call before StorageUploader.upload; show the problem with showError  
**Limits:** Not malware scanning; validate again on the server

<a id="c101"></a>
### 101. MediaPicker
`lib/12_common_features/media_picker.dart` · Device feature · 🟡🔌 1 test · Medium  
Pick a photo (camera or gallery) or files behind one interface, with a labelled fake for tests.  
**Keywords:** image picker, camera, gallery, file picker  
**Use:** Profile photos, receipts, attachments, document import  
**Needs:** image_picker, file_picker, flutter_riverpod  
**Wire:** ref.read(mediaPickerProvider); override with FakeMediaPicker in tests; iOS needs NSCameraUsageDescription / NSPhotoLibraryUsageDescription  
**Limits:** Bytes are read into memory (large videos are not a fit) (fake and filtering tested; DeviceMediaPicker needs a device and iOS usage strings)

<a id="c102"></a>
### 102. QR codes
`lib/12_common_features/qr_code.dart` · Device feature · 🟡🔌 3 tests · Medium  
Typed QR payloads (URL, Wi-Fi, email, phone, SMS, geo, contact, app link, text) with encode/parse, a QR renderer and a scanner view.  
**Keywords:** qr code, qr scanner, barcode, ticket check-in  
**Use:** Event check-in, sharing profiles, Wi-Fi, deep links, inventory  
**Needs:** mobile_scanner, pretty_qr_code  
**Wire:** Show QrCodeView(data: payload.encode()); handle QrScannerView.onScanned by payload type  
**Limits:** Scanner: Android, iOS, web, macOS only (payloads and rendering tested; scanning needs a camera (and camera permission))

<a id="c103"></a>
### 103. OCR (TextRecognizerService + extractFromText)
`lib/12_common_features/ocr.dart` · Device feature · 🟡🔌 4 tests · Medium  
On-device text recognition (ML Kit) behind an interface, plus rule-based extraction of totals, amounts, dates, emails, phones and URLs.  
**Keywords:** ocr, text recognition, receipt scan, scan text  
**Use:** Receipt scanning, business cards, document capture  
**Needs:** google_mlkit_text_recognition  
**Wire:** Pick a photo (#101) → recognizeFile → extractFromText → prefill a form for the user to confirm  
**Limits:** Common US/EU receipt formats only; not available on web/desktop (extraction rules and the fake tested; ML Kit needs Android/iOS (minSdk 21+, iOS 15.5+))

<a id="c104"></a>
### 104. Location (LocationService, Geofence, nearestPlaces)
`lib/12_common_features/location_service.dart` · Device feature · 🟡🔌 2 tests · Medium  
Current position and position stream behind an interface, geofences, and nearest-places ranking.  
**Keywords:** gps, current location, geofence, nearby places  
**Use:** Nearby services, check-in at a place, delivery radius, field work  
**Needs:** geolocator  
**Wire:** ref.read(locationServiceProvider); Android ACCESS_FINE_LOCATION, iOS NSLocationWhenInUseUsageDescription  
**Limits:** Straight-line distance, not routing (geofence/nearest and the fake tested; GPS needs a device and permissions)

<a id="c105"></a>
### 105. ShareService
`lib/12_common_features/share_service.dart` · Device feature · 🟡 1 test · Low  
Share text or a file through the system share sheet, behind an interface with a recording fake.  
**Keywords:** share, share sheet, share file  
**Use:** Exporting CSV/PDF, sharing results, inviting friends  
**Needs:** share_plus  
**Wire:** ref.read(shareServiceProvider).shareFile(name: 'report.csv', bytes: utf8Bytes(csv, bom: true), mimeType: 'text/csv')  
**Limits:** Outcome reporting varies by platform (fake tested; the system share sheet needs a device)

<a id="c106"></a>
### 106. Data export (CSV, JSON, PDF)
`lib/12_common_features/data_export.dart` · Utility · ✅ 3 tests · Low  
RFC 4180 CSV writer/reader, pretty JSON, UTF-8 bytes (with BOM for Excel), and a paginated PDF report.  
**Keywords:** export csv, export pdf, export json, report download  
**Use:** "Export my data", reports for teachers/managers, backups  
**Needs:** pdf  
**Wire:** Pair with ShareService (#105) to hand the file to the user  
**Limits:** Built-in PDF font is Latin-only (pass a TTF font otherwise)

<a id="c107"></a>
### 107. Daily reminders (scheduleDaily / nextDailyOccurrence)
`lib/12_common_features/reminder_scheduler.dart` · Device feature · 🟡🔌 1 test · Medium  
A reminder that repeats every day at a time, plus the pure "next occurrence" calculation.  
**Keywords:** daily reminder, recurring notification  
**Use:** Habit and study reminders, medication times  
**Needs:** flutter_local_notifications, timezone  
**Wire:** Pick the time from PreferenceProfile.preferredHour() (#121); Android needs core library desugaring  
**Limits:** Inexact on Android without the exact-alarm permission (next-occurrence maths tested; delivery needs a device and notification permission)

<a id="c136"></a>
### 136. AppMapView (OpenStreetMap)
`lib/12_common_features/map_view.dart` · Device feature · 🟡 no Flutter tests · Low  
An interactive map with markers, the user's position and tap callbacks, using OpenStreetMap tiles (no API key).  
**Keywords:** map, maps, markers, nearby, location map, openstreetmap, pins, directions, store locator, geolocation  
**Use:** Nearby places, event venues, delivery or clinic locations  
**Needs:** flutter_map, latlong2 (and location_service.dart for GeoPoint → geolocator)  
**Wire:** Set userAgentPackageName to your app id (OSM tile policy); get the user position from LocationService  
**Limits:** Public OSM tile servers are for light use only; no routing/directions; not tested by flutter test (analyzer-checked only; tiles need network and a device/web view)  
**Related:** 104 Location, 64 Geo distance

<a id="13-smart-features"></a>
## 13_smart_features — Smart features (rule-based, offline)

<a id="c108"></a>
### 108. Rule Conditions (JSON rules)
`lib/13_smart_features/rule_conditions.dart` · Algorithm module · ✅ 7 tests · Low  
A small JSON condition language (all/any/not, 13 operators, dotted paths, dates) shared by every configurable rule.  
**Keywords:** rules engine, json rules, conditions  
**Use:** Any business rule that should change without a new build — risk rules, automations, badges, suggestions  
**Needs:** Pure Dart  
**Wire:** Load JSON from an asset, a table or remote config → Condition.fromJson → evaluate against your data as a Map  
**Limits:** No arithmetic between fields (write a derived fact instead)

<a id="c109"></a>
### 109. Smart Matching
`lib/13_smart_features/smart_matching.dart` · Algorithm module · ✅ 5 tests · Medium  
Ranks candidates for a seeker by weighted, explainable criteria and can pair two groups one-to-one.  
**Keywords:** matching, match score, pairing, compatibility  
**Use:** Mentor/mentee, tutor/student, volunteer/task, roommates, teammates, donor/request  
**Needs:** Pure Dart  
**Wire:** Map your two models to criteria lambdas (jaccard, coverage, proximityScore, closeness, rangeOverlap, textSimilarity) → rank → list with percent + "why" chips  
**Limits:** Greedy one-to-one is not globally optimal; weights are your judgement; O(n·m)

<a id="c110"></a>
### 110. Recommendations
`lib/13_smart_features/recommendations.dart` · Algorithm module · ✅ 4 tests · Medium  
"You might also like…" from tag similarity, items liked together and popularity, each with a reason.  
**Keywords:** recommendations, suggested items, for you  
**Use:** Recipes, courses, articles, events, products, exercises  
**Needs:** Pure Dart  
**Wire:** liked = the user's favourites; histories = everyone's favourites (optional) → carousel with the reason as subtitle  
**Limits:** Only as good as the tags; no diversity control; scores are relative within one call

<a id="c111"></a>
### 111. Smart Priority Scoring
`lib/13_smart_features/priority_scoring.dart` · Algorithm module · ✅ 4 tests · Low  
Ranks items based on urgency, importance, effort and time waiting.  
**Keywords:** priority, urgency, task ranking, triage  
**Use:** Task managers, ticketing, appointments, incident reports  
**Needs:** Pure Dart  
**Wire:** Import service → map models (PriorityInput) → call scoring function (scorePriority / rankByPriority) → display results (band chip + reasons)  
**Limits:** Importance is self-reported; no task dependencies; ignores how much free time exists (pair with Smart scheduling)

<a id="c112"></a>
### 112. Risk Scoring
`lib/13_smart_features/risk_scoring.dart` · Algorithm module · ✅ 3 tests · Low  
Points-based scorecard from JSON rules: matched rules add points, the total maps to a level, and the rules explain why.  
**Keywords:** risk score, health risk, fraud risk, alert level  
**Use:** At-risk students, wellbeing check-ins, budget overspend, inspections, plant health  
**Needs:** Pure Dart  
**Wire:** Build facts from your data (attendance, trends) → assess → StatusBanner + reasons; trigger automations on "high"  
**Limits:** Not a validated predictive model — present as screening, never diagnosis; additive (no interactions)

<a id="c113"></a>
### 113. Trends
`lib/13_smart_features/trends.dart` · Algorithm module · ✅ 4 tests · Low  
Direction, change, moving averages, weekday patterns, volatility and unusual values for any daily metric.  
**Keywords:** trends, week over week, growth, change  
**Use:** Study minutes, spending, steps, sleep, mood, sales  
**Needs:** Pure Dart  
**Wire:** Log → dailySeries → SimpleLineChart + analyzeTrend label → insights  
**Limits:** Straight lines miss seasonality

<a id="c114"></a>
### 114. Predictions
`lib/13_smart_features/predictions.dart` · Algorithm module · ✅ 5 tests · Low  
Linear forecasts with a band, goal ETAs, on-pace checks and first-match rule predictions.  
**Keywords:** prediction, forecast, budget forecast, projection  
**Use:** Goal ETAs, syllabus completion, stock run-out, "likely to miss the deadline"  
**Needs:** Pure Dart  
**Wire:** Show "at your current pace…" under progress bars; colour by PaceStatus  
**Limits:** Cannot know about future events; diverges far beyond the data

<a id="c115"></a>
### 115. Insights
`lib/13_smart_features/insights.dart` · Algorithm module · ✅ 5 tests · Low  
Short, ranked sentences generated from the user's own numbers ("23% more than last week").  
**Keywords:** insights, tips, observations, summary cards  
**Use:** Weekly reviews, analytics screens, coaching apps  
**Needs:** Flutter (InsightCard); logic pure Dart  
**Wire:** dailySeries → generateInsights → InsightCards (optionally AiAssistant.rephrase with number check)  
**Limits:** English templates; a forgotten log looks like a zero

<a id="c116"></a>
### 116. Automation Rules
`lib/13_smart_features/automation.dart` · Algorithm module · ✅ 4 tests · Medium  
"When event X and condition Y, do actions Z" rules (JSON) run by a small engine with cooldowns and a log.  
**Keywords:** automation, triggers, if this then that  
**Use:** Award XP on completion, budget alerts, restock reminders, flag low grades  
**Needs:** Pure Dart  
**Wire:** Call engine.handle after writes; handlers call your services  
**Limits:** In-process only (runs while the app is open); no loop protection if handlers emit events

<a id="c117"></a>
### 117. Smart Scheduling
`lib/13_smart_features/smart_scheduling.dart` · Algorithm module · ✅ 4 tests · Medium  
Finds free time between events and places tasks by deadline and priority, explaining what didn't fit.  
**Keywords:** scheduling, free slots, conflicts, timetable  
**Use:** Study planners, auto-planning to-dos, shift slotting, "first time we're all free"  
**Needs:** Pure Dart  
**Wire:** Busy slots from your events → scheduleTasks → AgendaCalendar  
**Limits:** No task splitting; local time only

<a id="c118"></a>
### 118. Gamification
`lib/13_smart_features/gamification.dart` · Algorithm module · ✅ 4 tests · Low  
XP with a level curve, badges unlocked by JSON rules, fair leaderboard ranks, challenges, plus XP bar and badge grid widgets.  
**Keywords:** gamification, points, badges, levels, xp  
**Use:** Habit, study, fitness, volunteering, recycling apps  
**Needs:** Flutter (widgets); logic pure Dart  
**Wire:** Award XP in automation handlers; call newlyUnlocked after stat changes and celebrate  
**Limits:** Client-side XP can be cheated — compute server-side for competitive boards

<a id="c119"></a>
### 119. Activity Timeline
`lib/13_smart_features/activity_timeline.dart` · UI component · ✅ 2 tests · Low  
Chronological feed grouped under Today / Yesterday / weekday / date with a connecting line.  
**Keywords:** activity feed, timeline, history  
**Use:** History, shared-space feeds, order tracking, notification centres  
**Needs:** Flutter only  
**Wire:** Create events from your writes or AutomationEngine.log  
**Limits:** Renders all events (paginate long histories)

<a id="c120"></a>
### 120. Contextual Actions
`lib/13_smart_features/contextual_actions.dart` · Algorithm module · ✅ 3 tests · Low  
Suggests the 1–3 shortcuts that make sense now (time of day plus app facts), with dismissal cooldowns.  
**Keywords:** contextual actions, smart suggestions, next action  
**Use:** Home screens, quick-add bars, smart reminders  
**Needs:** Flutter (bar); logic pure Dart  
**Wire:** Add facts from your data (low stock, minutes today); map action ids to navigation  
**Limits:** Only as smart as the facts you pass; dismissals in memory unless persisted

<a id="c121"></a>
### 121. Personalization
`lib/13_smart_features/personalization.dart` · Algorithm module · ✅ 4 tests · Low  
Learns preferences from interactions with time decay and reorders content; learns the user's active hour.  
**Keywords:** personalization, preferences, adaptive ui  
**Use:** Feeds, catalogues, "your subjects first", reminder timing  
**Needs:** Pure Dart  
**Wire:** Record on taps/favourites; persist JSON with PrefsStore; show topKeys in settings with Reset  
**Limits:** Filter bubbles; single device unless synced

<a id="c122"></a>
### 122. Accessibility
`lib/13_smart_features/accessibility.dart` · Accessibility · ✅ 5 tests · Low  
WCAG contrast checks, an in-app accessibility settings scope, screen-reader announcements and 48×48 tap targets.  
**Keywords:** accessibility, a11y, text scale, contrast, screen reader  
**Use:** Every app — especially for older or low-vision users  
**Needs:** Flutter only  
**Wire:** Wrap MaterialApp.builder's child in AccessibilityScope; label icon buttons  
**Limits:** High contrast regenerates only colorScheme; contrast maths assumes opaque colours

<a id="c123"></a>
### 123. Voice Commands
`lib/13_smart_features/voice_input.dart` · Device feature · 🟡🔌 5 tests · Medium  
Speech-to-text behind an interface (device engine + labelled fake), a rule-based command parser with natural-time understanding, and a mic button.  
**Keywords:** voice input, speech to text, voice commands, microphone  
**Use:** Hands-busy apps, quick capture, accessibility, voice search  
**Needs:** speech_to_text, flutter_riverpod  
**Wire:** Android RECORD_AUDIO + RecognitionService query; iOS microphone and speech usage strings  
**Limits:** English phrases only; always keep a keyboard path (parser, button and fake tested; the device recogniser needs a microphone and permissions)

<a id="c124"></a>
### 124. Offline-First Repository
`lib/13_smart_features/offline_first_repository.dart` · Sync module · 🟡🔌 6 tests · High  
Local-first Repository with a durable write queue and push/pull sync using last-write-wins in both directions.  
**Keywords:** offline first, sync, conflict resolution  
**Use:** Field work, inspections, clinics, poor connectivity  
**Needs:** sqflite (via OfflineQueue)  
**Wire:** local = SqfliteRepository, remote = SupabaseRepository; sync on reconnect/resume/pull-to-refresh  
**Limits:** Whole-item last-write-wins (field edits can be lost); pulls everything; device clocks can be wrong (sync logic tested with in-memory SQLite and a flaky fake remote; needs a backend and does not run on the web (sqflite))

<a id="c125"></a>
### 125. Real-Time Collaboration
`lib/13_smart_features/realtime_collaboration.dart` · Real-time module · 🟡🔌 5 tests · High  
A shared key → value document that converges on every device despite late, reordered or duplicated messages (LWW-map CRDT).  
**Keywords:** realtime collaboration, crdt, shared editing, live updates  
**Use:** Shared shopping/packing lists, family boards, live scoreboards, collaborative checklists  
**Needs:** supabase_flutter (broadcast transport)  
**Wire:** One key per item; persist exportState() — broadcast keeps no history  
**Limits:** Per-key granularity (not text editing); tombstones never garbage-collected (CRDT, protocol and in-memory hub tested; the Supabase transport needs a project with Realtime)

<a id="14-ai"></a>
## 14_ai — AI (LLM, chat, JSON, vision, speech)

<a id="c126"></a>
### 126. AI Text Client
`lib/14_ai/ai_text_client.dart`, `lib/14_ai/ai_edge_function_client.dart` · AI module · 🟡🔌 4 tests · Low  
The provider-agnostic contract every AI feature uses: AiRequest (prompt, system, chat history, images, JSON mode) in, text out, AiFailure with stable codes; a scripted fake and a demo client; the Supabase edge-function client.  
**Keywords:** ai interface, llm client, prompt, completion, fake ai, demo mode, supabase ai, edge function, vision request, ai error handling  
**Use:** Any AI feature (pick the implementation in one place)  
**Needs:** flutter_riverpod; ai_edge_function_client.dart adds supabase_flutter (via EdgeFunctionClient)  
**Wire:** Override aiTextClientProvider with aiClientFromEnvironment(authToken:, onUnauthorized:) (137; omit both without login), EdgeFunctionAiClient(EdgeFunctionClient.supabase(client)) or FakeAiTextClient for tests/demos  
**Limits:** No streaming (contract and edge client tested with fakes; a real model needs a key or a deployed server)  
**Related:** 137 AI providers, 127 AI Assistant, 128 ai-complete, 138 AI JSON, 139 AI Chat

<a id="c127"></a>
### 127. AI Assistant (with rule-based fallbacks)
`lib/14_ai/ai_assistant.dart` · AI module · ✅ 10 tests · Medium  
Summarise, classify, extract fields and rephrase — each with validated output, an honest source label and a rule-based fallback.  
**Keywords:** ai summary, classify, extract, translate, answer questions, describe image, ocr with ai, suggestions, fallback  
**Use:** Free-text input the rules can't parse; friendlier wording of rule-based insights  
**Needs:** Pure Dart over AiTextClient  
**Wire:** AiAssistant(ref.read(aiTextClientProvider), enabled: settings.ai); show an "AI" chip only when !usedFallback  
**Limits:** Prompt injection reduced, not prevented — never let model output trigger actions without confirmation (tested with FakeAiTextClient; quality of real model output is not tested)

<a id="c137"></a>
### 137. AI providers (Gemini / OpenAI-compatible / Anthropic / proxy)
`lib/14_ai/ai_providers.dart` · AI module · 🟡🔌 22 tests · Low  
Real AiTextClient implementations over HTTP — Gemini, OpenAI-compatible (OpenAI, Groq, OpenRouter, Ollama…), Anthropic, or your own server proxy — chosen by --dart-define, with a labelled demo fallback.  
**Keywords:** llm, gemini, openai, groq, openrouter, claude, anthropic, ollama, api key, dart-define, proxy, ai backend, vision, images  
**Use:** Any AI feature; proxy mode for anything distributed  
**Needs:** http  
**Wire:** ProviderScope(overrides: [aiTextClientProvider.overrideWithValue(aiClientFromEnvironment(authToken: auth.accessToken, onUnauthorized: auth.handleUnauthorized))]) — authToken is read before every proxy request, so refreshed tokens and sign-out are followed  
**Limits:** No streaming; a key passed with --dart-define is extractable from the app binary (request/response mapping tested with MockClient; no live provider call was made)  
**Related:** 126 AI Text Client, 127 AI Assistant, 139 AI Chat, 142 FastAPI AI proxy, 128 ai-complete

<a id="c138"></a>
### 138. AI JSON helpers
`lib/14_ai/ai_json.dart` · AI module · ✅ 7 tests · Low  
Structured output from a model: JSON mode, tolerant extraction (fences, prose), required-key/custom validation with one repair round, and null-safe readers.  
**Keywords:** structured output, json mode, extraction, parse ai response, schema, invalid json, repair, function calling alternative  
**Use:** Extracting fields, generating plans/quizzes/lists, classification with reasons  
**Needs:** Pure Dart (ai_text_client.dart)  
**Wire:** Ask for an exact shape in the prompt, then read fields with readString/readNum/readDate/readEnum  
**Limits:** Validation is what you write; no JSON-schema engine  
**Related:** 127 AI Assistant, 137 AI providers

<a id="c139"></a>
### 139. AI Chat (ChatController + AiChatView)
`lib/14_ai/ai_chat.dart` · AI module · ✅ 7 tests · Low  
A complete chatbot: Riverpod controller (history window, app context injection, retry, offline fallback reply) and a chat UI with suggestions, typing indicator, error banner and an AI label.  
**Keywords:** chatbot, chat, assistant, conversation, ai tutor, support bot, context-aware assistant, faq bot, messages  
**Use:** AI tutors, support assistants, "ask about your data" features  
**Needs:** flutter_riverpod, ai_text_client.dart, MarkdownView (02)  
**Wire:** NotifierProvider<ChatController, ChatState>(() => ChatController(config)); AiChatView(state, onSend, onRetry, suggestions)  
**Limits:** No streaming or persistence of the conversation (save messages yourself) (tested with FakeAiTextClient; real model quality not tested)  
**Related:** 137 AI providers, 127 AI Assistant, 141 Text to speech, 123 Voice Commands, 19 MarkdownView

<a id="c140"></a>
### 140. Embeddings + SemanticIndex
`lib/14_ai/ai_embeddings.dart` · AI module · 🟡🔌 5 tests · Medium  
Semantic search and "similar items": embed items once, rank by cosine similarity; falls back to an offline lexical embedding when no key or the API fails.  
**Keywords:** semantic search, embeddings, vector search, similar items, rag, retrieval, related content, recommendations, search by meaning  
**Use:** Search notes/FAQs/courses by meaning, related items, retrieval for grounded answers  
**Needs:** http (remote embedders)  
**Wire:** Build once after loading items; feed top hits into AiAssistant.answer(context:)  
**Limits:** In-memory, brute force (fine for a few thousand items); LocalHashEmbedding is word overlap, not meaning (ranking, fallback and request/response mapping tested offline; no live embedding call)  
**Related:** 110 Recommendations, 96 ListQuery, 127 AI Assistant (answer with context)

<a id="c141"></a>
### 141. Text to speech
`lib/14_ai/ai_speech.dart` · AI module · 🟡 2 tests · Low  
Reads text aloud with the device engine (flutter_tts) behind a small interface, plus a play/stop button and a fake for tests.  
**Keywords:** tts, text to speech, read aloud, speak, voice output, accessibility, voice assistant  
**Use:** Voice assistants, accessibility, language learning  
**Needs:** flutter_tts  
**Wire:** Android 11+: add the TTS_SERVICE <queries> intent to AndroidManifest (see file header)  
**Limits:** Voice/language availability depends on the device (fake and button tested; device speech needs a real device/engine)  
**Related:** 123 Voice Commands (speech to text), 139 AI Chat, 122 Accessibility

<a id="backend-snippets"></a>
## backend_snippets — Server: FastAPI snippets

<a id="c142"></a>
### 142. FastAPI AI proxy
`backend_snippets/ai_proxy_fastapi/ai_proxy.py` · Backend snippet (Python) · 🟡🔌 no Flutter tests · Low  
The server half of ProxyAiClient for a FastAPI backend: auth via your dependency, validation, per-user rate limit, Gemini call with a server-held key, standard envelope.  
**Keywords:** fastapi, python backend, ai proxy, server-side key, secure api key, gemini proxy, rate limit  
**Use:** Any AI feature in a FastAPI + Postgres stack  
**Needs:** fastapi, httpx (Python); GEMINI_API_KEY env  
**Wire:** app.include_router(build_ai_router(require_user=get_current_user)); Flutter: ProxyAiClient(url: '$api/ai/complete', authToken: auth.accessToken)  
**Limits:** Rate limit is in-memory (one process); no moderation beyond Gemini's filters (5 pytest tests (python -m pytest backend_snippets/ai_proxy_fastapi) with a mocked Gemini; no live call)  
**Related:** 137 AI providers (ProxyAiClient), 128 ai-complete Edge Function, 130 TokenAuthService

<a id="supabase"></a>
## supabase — Server: Supabase edge function

<a id="c128"></a>
### 128. ai-complete Edge Function
`supabase/functions/ai-complete/index.ts` · AI module · 🟡🔌 9 tests · Medium  
Server function that verifies the user, validates input, calls Gemini with a server-held key and returns the standard envelope.  
**Keywords:** supabase edge function, deno, ai backend, server-side key, gemini proxy  
**Use:** Behind EdgeFunctionAiClient  
**Needs:** Deno (no imports), Gemini API  
**Wire:** supabase secrets set GEMINI_API_KEY=…; supabase functions deploy ai-complete  
**Limits:** No per-user usage caps or moderation (add before launch); CORS allows any origin (JWT still required) (8 Deno tests with a fake fetch; a live Gemini call is not tested; needs a Supabase project and key)  
**Related:** 126 AI Text Client, 142 FastAPI AI proxy
