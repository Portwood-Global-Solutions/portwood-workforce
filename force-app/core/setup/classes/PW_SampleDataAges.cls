/**
 * Ages for the sample-data people rules (card SET-009): the guardian and byAge kinds, and birthdates
 * that fit a household role, as tools/sample-data/generate.ts and households.ts make them. Only
 * family households make minors, and every minor's guardian is the adult who manages the household.
 */
public with sharing class PW_SampleDataAges {
    private final PW_SampleDataRules.Draft draft;
    private final PW_SampleDataRules rules;

    /**
     * Ages for one record.
     * @param draft the record being made
     */
    public PW_SampleDataAges(PW_SampleDataRules.Draft draft) {
        this.draft = draft;
        this.rules = draft.rules;
    }

    /**
     * guardian: a minor's guardian is the adult who manages their household.
     * @param rule the guardian rule
     * @return the guardian's Id, or null (an adult, or a guardian not yet inserted)
     */
    public Object guardian(Map<String, Object> rule) {
        String birthdate = PW_SampleDataHouseholdNames.ruleText(rule, 'birthdate', 'Birthdate');
        Integer minorBelow = PW_SampleDataRules.num(rule, 'minorBelow', 18).intValue();
        if (!isMinor(draft.record.get(birthdate), minorBelow)) {
            return null;
        }
        PW_SampleDataHouseholdLayout layout = PW_SampleDataHouseholdLayout.kept(rules, draft.planObject.apiName);
        Integer managerIndex = layout == null ? null : layout.managerOf.get(draft.index);
        SObject manager = managerIndex == null ||
            managerIndex == draft.index
            ? null
            : layout.managers.get(managerIndex);
        if (manager != null && !isMinor(manager.get(birthdate), minorBelow)) {
            if (manager.Id != null) {
                return manager.Id;
            }
            rules.links.link(draft.record, draft.field.apiName, manager);
            return null;
        }
        // A minor outside a family has no guardian to point at, so they are made an adult. With the
        // plan's own rules this never happens: only family households make minors.
        draft.record.put(birthdate, birthdateFor(minorBelow, 70));
        return null;
    }

    /**
     * byAge: the minor rule when the Contact in the `contact` field is a minor, else the adult rule.
     * @param rule the byAge rule
     * @return the branch rule's value
     */
    public Object byAge(Map<String, Object> rule) {
        String contactField = (String) rule.get('contact');
        Integer minorBelow = PW_SampleDataRules.num(rule, 'minorBelow', 18).intValue();
        Id contactId = (Id) draft.record.get(contactField);
        Object born;
        if (contactId != null) {
            String birthdate = birthdateField(
                contactId.getSObjectType().getDescribe(SObjectDescribeOptions.DEFERRED).getName()
            );
            born = new PW_SampleDataRecords().copyValue(draft, contactField, birthdate);
        }
        String branch = isMinor(born, minorBelow) ? 'minor' : 'adult';
        Map<String, Object> branchRule = (Map<String, Object>) rule.get(branch);
        if (branchRule == null) {
            return null;
        }
        draft.random = rules.random(draft.planObject.apiName + '.' + draft.field.apiName + '.' + branch, draft.index);
        return rules.valueOf(draft, branchRule);
    }

    /**
     * A birthdate that fits the person's household role, when the object has a guardian rule.
     * @param role manager, partner, minor, or solo (left as the plan made it)
     */
    public void shapeAge(String role) {
        PW_SampleDataPlanReader.PlanField guardianField = guardianOf(draft.planObject);
        if (role == PW_SampleDataHouseholdLayout.SOLO || guardianField == null) {
            return;
        }
        Integer minorBelow = PW_SampleDataRules.num(guardianField.rule, 'minorBelow', 18).intValue();
        Integer adult = Math.max(minorBelow, 18);
        Date born;
        if (role == PW_SampleDataHouseholdLayout.MANAGER) {
            born = birthdateFor(adult + 12, adult + 40);
        } else if (role == 'partner') {
            born = birthdateFor(adult + 10, adult + 44);
        } else {
            born = birthdateFor(Math.max(1, minorBelow - 9), minorBelow - 1);
        }
        draft.record.put(PW_SampleDataHouseholdNames.ruleText(guardianField.rule, 'birthdate', 'Birthdate'), born);
    }

    /**
     * A birthdate that makes someone between minAge and maxAge years old today.
     * @param minAge the youngest
     * @param maxAge the oldest
     * @return the birthdate
     */
    public Date birthdateFor(Integer minAge, Integer maxAge) {
        PW_SampleDataRandom random = rules.random(draft.planObject.apiName + '.birthdate.household', draft.index);
        return rules.today.addDays(-random.between(minAge * 365 + 10, maxAge * 365 + 300));
    }

    private Boolean isMinor(Object born, Integer minorBelow) {
        if (born == null) {
            return false;
        }
        Date birthday = (Date) born;
        Integer age = rules.today.year() - birthday.year();
        if (Date.newInstance(rules.today.year(), birthday.month(), birthday.day()) > rules.today) {
            age--;
        }
        return age < minorBelow;
    }

    // The birthdate field the object's guardian rule reads, or Birthdate.
    private String birthdateField(String objectName) {
        PW_SampleDataPlanReader.PlanObject planObject = rules.plan.objectNamed(objectName);
        PW_SampleDataPlanReader.PlanField guardianField = planObject == null ? null : guardianOf(planObject);
        return guardianField == null
            ? 'Birthdate'
            : PW_SampleDataHouseholdNames.ruleText(guardianField.rule, 'birthdate', 'Birthdate');
    }

    private static PW_SampleDataPlanReader.PlanField guardianOf(PW_SampleDataPlanReader.PlanObject planObject) {
        for (PW_SampleDataPlanReader.PlanField field : planObject.fields) {
            if (field.kind == 'guardian') {
                return field;
            }
        }
        return null;
    }
}
