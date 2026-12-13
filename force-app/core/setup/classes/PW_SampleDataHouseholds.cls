/**
 * The household rule kind for PW_SampleDataPeople (card SET-009), as tools/sample-data/households.ts
 * applies it. About `share` of the people live in family households of `size` people
 * (PW_SampleDataHouseholdLayout): the first member manages the household and the second is a partner
 * half the time; everyone else is a minor. Family members share the manager's last name and address,
 * and their birthdates fit their role (PW_SampleDataAges), so the manager is every minor's guardian.
 * With `solo`, everyone else gets a household Account of their own, named from their own name and
 * managed by them, as Portwood does for a volunteer with no Account (A15).
 */
public with sharing class PW_SampleDataHouseholds {
    private static final List<String> ADDRESS_FIELDS = new List<String>{
        'MailingStreet',
        'MailingCity',
        'MailingState',
        'MailingPostalCode'
    };

    /** The household flag field of each object household rules point at, read from the plan once. */
    private static Map<String, String> householdFlags;

    private final PW_SampleDataRules.Draft draft;
    private final PW_SampleDataRules rules;

    /**
     * The household rule for one record.
     * @param draft the record being made, with its field and random stream
     */
    public PW_SampleDataHouseholds(PW_SampleDataRules.Draft draft) {
        this.draft = draft;
        this.rules = draft.rules;
    }

    /**
     * household: points the person at their household Account and sets the manager flag.
     * @param rule the household rule
     * @return the Account's Id, or null when it is not inserted yet (the job fills it)
     */
    public Object value(Map<String, Object> rule) {
        PW_SampleDataHouseholdLayout layout = PW_SampleDataHouseholdLayout.of(draft, rule);
        String role = layout.roles.get(draft.index);
        String managerFlag = (String) rule.get('managerFlag');
        if (managerFlag != null) {
            draft.record.put(
                managerFlag,
                role == PW_SampleDataHouseholdLayout.MANAGER || role == PW_SampleDataHouseholdLayout.SOLO
            );
        }
        if (role == null) {
            return null;
        }
        String lookup = draft.field.apiName;
        if (role == PW_SampleDataHouseholdLayout.MANAGER || role == PW_SampleDataHouseholdLayout.SOLO) {
            new PW_SampleDataAges(draft).shapeAge(role);
            SObject account = newAccount(layout, rule, role);
            if (role == PW_SampleDataHouseholdLayout.MANAGER) {
                layout.accounts.put(draft.index, account);
                layout.managers.put(draft.index, draft.record);
            }
            rules.links.link(draft.record, lookup, account);
            return null;
        }
        new PW_SampleDataAges(draft).shapeAge(role);
        Integer managerIndex = layout.managerOf.get(draft.index);
        takeFamilyValues(layout.managers.get(managerIndex), (String) rule.get('accountName'));
        SObject account = layout.accounts.get(managerIndex);
        if (account.Id != null) {
            return account.Id;
        }
        rules.links.link(draft.record, lookup, account);
        return null;
    }

    /**
     * Unchecks the household flag on an Account the plan makes itself: only household rules make
     * household Accounts (tools/sample-data/generate.ts does the same).
     * @param draft the record being made
     */
    public static void markNotHousehold(PW_SampleDataRules.Draft draft) {
        if (householdFlags == null) {
            householdFlags = new Map<String, String>();
            for (PW_SampleDataPlanReader.PlanObject candidate : draft.rules.plan.objects) {
                addFlags(candidate);
            }
        }
        String flag = householdFlags.get(draft.planObject.apiName);
        if (flag != null) {
            draft.record.put(flag, false);
        }
    }

    private static void addFlags(PW_SampleDataPlanReader.PlanObject candidate) {
        for (PW_SampleDataPlanReader.PlanField field : candidate.fields) {
            if (field.kind == 'household' && field.rule.get('accountFlag') != null) {
                householdFlags.put(field.referenceTo, (String) field.rule.get('accountFlag'));
            }
        }
    }

    // A new household Account, flagged, keyed after the plan's own Accounts, and named.
    private SObject newAccount(PW_SampleDataHouseholdLayout layout, Map<String, Object> rule, String role) {
        String accountType = draft.field.referenceTo;
        PW_SampleDataPlanReader.PlanObject accountPlan = rules.plan.objectNamed(accountType);
        SObject account = (SObject) Type.forName(accountType).newInstance();
        String flag = (String) rule.get('accountFlag');
        if (flag != null) {
            account.put(flag, true);
        }
        for (
            PW_SampleDataPlanReader.PlanField field : accountPlan == null
                ? new List<PW_SampleDataPlanReader.PlanField>()
                : accountPlan.fields
        ) {
            if (field.kind == 'sampleKey') {
                account.put(
                    field.apiName,
                    rules.sampleKey(accountType, PW_SampleDataHouseholdLayout.countOf(rules, accountPlan) + layout.made)
                );
            }
        }
        layout.made++;
        String template = PW_SampleDataHouseholdNames.ruleText(rule, 'accountName', '{LastName} Household');
        // A household of one takes its person's name as it is: two Lee Households are fine.
        account.put(
            'Name',
            role == PW_SampleDataHouseholdLayout.SOLO
                ? new PW_SampleDataHouseholdNames(draft).render(template)
                : new PW_SampleDataHouseholdNames(draft).familyName(template, accountType)
        );
        rules.links.addParent(account);
        return account;
    }

    // A family member takes the manager's name fields and address.
    private void takeFamilyValues(SObject manager, String template) {
        List<String> fields = PW_SampleDataHouseholdNames.placeholders(
            template == null ? '{LastName} Household' : template
        );
        fields.addAll(ADDRESS_FIELDS);
        Map<String, Object> populated = manager.getPopulatedFieldsAsMap();
        for (String name : fields) {
            if (populated.containsKey(name)) {
                draft.record.put(name, populated.get(name));
            }
        }
    }
}
