/**
 * Tests for PW_SampleDataPlaces (card SET-009): each place kind gives the value the plan asks for,
 * from the plan's word lists, and the same seed gives the same value.
 */
@IsTest(testFor='ApexClass:PW_SampleDataPlaces')
private class PW_SampleDataPlacesTest {
    private static User admin() {
        return PW_TestDataFactory.user().withPermissionSetGroup('PW_Admin').insertOne();
    }

    private static PW_SampleDataRules rules(String seed) {
        PW_SampleDataPlanReader.Plan plan = new PW_SampleDataPlanReader.Plan();
        plan.words = PW_SampleDataPlanReader.read().words;
        return new PW_SampleDataRules(seed, plan, new PW_SampleDataRules.State());
    }

    private static PW_SampleDataRules.Draft draft(PW_SampleDataRules rules, SObject record, String fieldName) {
        PW_SampleDataRules.Draft result = new PW_SampleDataRules.Draft();
        result.rules = rules;
        result.planObject = new PW_SampleDataPlanReader.PlanObject();
        result.planObject.apiName = String.valueOf(record.getSObjectType());
        result.record = record;
        result.index = 3;
        result.field = new PW_SampleDataPlanReader.PlanField();
        result.field.apiName = fieldName;
        result.random = rules.random(result.planObject.apiName + '.' + fieldName, result.index);
        return result;
    }

    private static Object value(PW_SampleDataRules rules, String kind) {
        PW_SampleDataRules.Draft draft = draft(rules, new PW_Location__c(), 'PW_Street__c');
        return rules.valueOf(draft, new Map<String, Object>{ 'kind' => kind });
    }

    @IsTest
    static void placeKindsGiveWhatThePlanAsks() {
        System.runAs(admin()) {
            PW_SampleDataRules rules = rules('42');

            String street = (String) value(rules, 'street');
            String postalCode = (String) value(rules, 'postalCode');
            String ip = (String) value(rules, 'ip');
            Integer houseNumber = Integer.valueOf(street.substringBefore(' '));
            Integer lastPart = Integer.valueOf(ip.substringAfterLast('.'));

            Assert.isTrue(
                houseNumber >= 100 &&
                    houseNumber <= 9899 &&
                    rules.words('streets').contains(street.substringAfter(' ')),
                'street is a house number and a street from the list: ' + street
            );
            Assert.isTrue(rules.words('towns').contains((String) value(rules, 'city')), 'city comes from the list');
            Assert.isTrue(rules.words('states').contains((String) value(rules, 'state')), 'state comes from the list');
            Assert.isTrue(
                postalCode.length() == 5 && postalCode.startsWith('00') && Integer.valueOf(postalCode) < 500,
                'postal codes are below 00500, which no real place uses: ' + postalCode
            );
            Assert.isTrue(
                rules.words('timeZones').contains((String) value(rules, 'timeZone')),
                'timeZone comes from the list'
            );
            Assert.isTrue(
                rules.words('ipPrefixes').contains(ip.substringBeforeLast('.')) && lastPart >= 1 && lastPart <= 254,
                'ip is a sample prefix and a host number: ' + ip
            );
            Assert.isTrue(
                rules.words('userAgents').contains((String) value(rules, 'userAgent')),
                'userAgent comes from the list'
            );
            Assert.areEqual(street, value(rules('42'), 'street'), 'the same seed gives the same value');
            Assert.areNotEqual(street, value(rules('43'), 'street'), 'another seed gives another value');
        }
    }

    @IsTest
    static void geoSetsBothPartsOfTheLocation() {
        System.runAs(admin()) {
            PW_SampleDataRules rules = rules('42');
            PW_SampleDataRules.Draft draft = draft(rules, new PW_Location__c(), 'PW_Geolocation__c');

            Object result = rules.valueOf(draft, new Map<String, Object>{ 'kind' => 'geo' });
            Decimal latitude = (Decimal) draft.record.get('PW_Geolocation__Latitude__s');
            Decimal longitude = (Decimal) draft.record.get('PW_Geolocation__Longitude__s');

            Assert.isNull(result, 'geo puts its values on the record itself');
            Assert.isTrue(latitude >= 41.6 && latitude <= 42.0, 'latitude is near Chicago: ' + latitude);
            Assert.isTrue(longitude >= -87.9 && longitude <= -87.5, 'longitude is near Chicago: ' + longitude);
            Assert.isTrue(latitude.scale() <= 6, 'six decimal places at most');
        }
    }
}
