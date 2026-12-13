# Report names

One file per module that ships reports and dashboards. Each lists the API names and labels of its
folders, report types, reports, and dashboards, so scenarios, how-to articles, and the staff-only
folder cards (WVR-008, IMP-007, PLT-008) all use the same names. The report metadata itself is built by
the report card in `force-app/core/main/default/`; nothing is generated from these files yet.

Every folder is shared View with the group `PW_All_Staff` and has no public access.
