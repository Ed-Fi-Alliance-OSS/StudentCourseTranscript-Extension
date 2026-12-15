-- SPDX-License-Identifier: Apache-2.0
-- Licensed to the Ed-Fi Alliance under one or more agreements.
-- The Ed-Fi Alliance licenses this file to you under the Apache License, Version 2.0.
-- See the LICENSE and NOTICES files in the project root for more information.

DECLARE @SystemDescriptorsId INT
SELECT @SystemDescriptorsId = ResourceClaimId
FROM   [dbo].[ResourceClaims]
WHERE  ResourceName = 'systemDescriptors'

IF NOT EXISTS (SELECT 1
               FROM   [dbo].[ResourceClaims]
               WHERE  ClaimName = 'http://ed-fi.org/ods/identity/claims/ed-fi-x/courseSequenceDescriptor')
INSERT INTO [dbo].[ResourceClaims]
            ([ResourceName],
             [ClaimName],
             [ParentResourceClaimId])
VALUES      ('courseSequenceDescriptor',
             'http://ed-fi.org/ods/identity/claims/ed-fi-x/courseSequenceDescriptor',
             @SystemDescriptorsId)

DECLARE @RelationshipBasedDataId INT
SELECT @RelationshipBasedDataId = ResourceClaimId
FROM   [dbo].[ResourceClaims]
WHERE  ResourceName = 'relationshipBasedData'

IF NOT EXISTS (SELECT 1
               FROM   [dbo].[ResourceClaims]
               WHERE  ClaimName = 'http://ed-fi.org/ods/identity/claims/ed-fi-x/studentCourseTranscript')
INSERT INTO [dbo].[ResourceClaims]
            ([ResourceName],
             [ClaimName],
             [ParentResourceClaimId])
VALUES      ('studentCourseTranscript',
             'http://ed-fi.org/ods/identity/claims/ed-fi-x/studentCourseTranscript',
             @RelationshipBasedDataId)
