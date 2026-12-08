---
title: "Keeping your account secure"
summary: "Your password, two-step verification, the devices you're signed in on, and your account settings."
chapter: team
position: 3
learn:
  - How to turn on two-step verification and use backup codes.
  - How to see where you're signed in, and sign out other devices.
  - How to change or reset your password, and what happens after too many wrong tries.
  - What your account settings hold, including how to delete your account.
  - What Magpie records about who did what, and where to see the audit log.
keywords: [security, password, reset password, forgot password, change password, 2fa, two-factor, two-step, mfa, authenticator, backup codes, session, sessions, device, devices, sign out, log out, locked out, account, profile, photo, dark mode, audit, audit log, audit trail, user activity, delete account]
---
Your Magpie account is yours, not your organization's: the same email, password and two-step verification work in every organization you belong to.

## Your account
Choose your name at the bottom of the sidebar, or **More › Your account** on a phone.

- **Profile**: **Add a photo** (shown next to your name to people in your organizations) and your **Name**. Your **Email** is shown but can't be changed here. **Time zone** starts on **Use organization time zone**, so you see the same times as your team. Pick a zone if you work somewhere else: times you see then follow it in every organization you belong to, and new organizations you create start with it.
- **Appearance**: **Automatic** follows your device's light or dark setting, or choose **Light** or **Dark**.
- **Password & signed-in devices**, **Your organizations** and **Sign out**.

![Your account, with the profile photo, name, email and time zone, the Appearance choice, and links to Password & signed-in devices and Your organizations](security-account "Your account")

## Change or reset your password
Go to **Your account › Password & signed-in devices**. Under **Change password**, type your **Current password**, then a **New password** of at least 12 characters twice, and choose **Change password**. Changing it signs you out on every other device.

If you've forgotten it, choose **Forgot password?** on the sign-in page and then **Email me a reset link**.

After 10 wrong passwords in a row, your account locks. Magpie emails you a link to unlock it, or it unlocks on its own after an hour.

## Turn on two-step verification
With two-step verification, signing in needs a code from your phone as well as your password, so a stolen password isn't enough. You'll need an authenticator app such as 1Password, Google Authenticator or Authy.

1. Go to **Your account › Password & signed-in devices** and, under **Two-step verification**, choose **Turn on**.
2. Scan the QR code with your authenticator app. On a phone, choose **Open in your authenticator app** instead, or **Can't scan? Enter this key** to type it in.
3. Type the 6-digit code the app shows and choose **Turn on**.
4. Save the 10 backup codes Magpie shows, then choose **I've saved them**.

Each backup code signs you in once, if you lose your phone. They're only shown this once.

> Tip: Keep your backup codes in a password manager or somewhere safe away from your phone.

From then on, after your password Magpie asks you to **Enter your code**: type the code from your app, or a backup code, and choose **Verify**. Five wrong codes, or taking longer than five minutes, sends you back to sign in again.

The **Two-step verification** section shows when you turned it on and how many backup codes are left. To get a fresh set, turn it off and on again; you'll scan a new QR code. To turn it off, type your password and a code, and choose **Turn off**.

## See where you're signed in
**Signed-in devices** lists the browsers and apps you've used in the last 30 days (up to 20), like *Chrome on macOS*, with when each was last active and its internet address. The one you're using says **This device**.

- **Sign out** next to a device ends that session.
- **Sign out all other devices** ends every session except this one, including older ones not shown in the list.

When you sign in, **Keep me signed in on this device** keeps you signed in. Without it, Magpie signs you out after 12 hours without use.

![Password & signed-in devices, with the Change password form, the Two-step verification section and the list of signed-in devices](security-devices "Your account › Password & signed-in devices")

Phones signed in to the Magpie apps for offline counting also hold a sign-in for syncing. People who manage API tokens can end those under **Settings › API & webhooks**; see [Sign out mobile devices](/help/api#sign-out-mobile-devices).

## Delete your account
Under **Delete account** on **Your account**, type your password and choose **Delete**. Your name, email, password, two-step sign-in, photo and the list of your signed-in devices (with their IP addresses and browsers) are removed straight away, and you're signed out everywhere. Stock changes and other work you did stay with each organization, shown as made by *Deleted user*.

If you're the only owner of an organization, make someone else an owner or schedule the organization's deletion first, even if nobody else is in it, so it isn't left with nobody who can manage or close it. See [Organizations, ownership and your data](/help/organizations). Deleting your account doesn't delete an organization on its own.

## What Magpie records
Magpie keeps a record of who did what, which nobody can edit:

- Every stock change, with who made it, when and why, is in **Activity**. See [Activity](/help/activity).
- Changes to an item's details are on its **Full history** page, under **Edits**.
- **Settings › Security & audit › Audit log** lists every other change, like edits to settings, people and roles, with who made it, when, and the IP address and device it came from.
- **Settings › Security & audit › User activity** shows, for each person, their stock changes, count entries and other actions, and when they were last active.

Magpie also records security changes to your account, like a new password or two-step verification being turned on or off, and every visit from support (see [Letting support help you](/help/support-access)).

## Audit log and user activity
Both are in **Settings**, under **Security & audit**. They're for people whose role lets them view reports and view the audit log and user activity: the built-in Owner, Admin and Manager roles.

Stock changes have their own record in **Activity** (see [Activity and history](/help/activity)). The **Audit log** is everything else, newest first: one line per change, with **When**, **Person**, **What** (like *Item updated* or *Purchase order approved*), **Record** (linked when it has its own page), **Details** (what changed, from and to) and **From** (the IP address and device it came from). Changes made by support staff while you'd allowed [support access](/help/support-access) show their name followed by *(support)*. Choose **About** to see one kind of record, such as *Item* or *Purchase order*. Lines in the audit log can't be edited or deleted.

![The Audit log in Settings: a list of recent changes with when, who, what happened, the record, the details and where it came from](reports-audit-log "Settings › Security & audit › Audit log")

**User activity** has one line per person: how many stock changes, count entries and other actions they made, and when they were last active. Pick dates to see a period.

Both have **Filters**, **Save this view**, and **CSV**, **Excel** and **PDF** downloads, which work as they do on reports (see [Reports and exports](/help/reports)). Downloads need a role that can export data.
