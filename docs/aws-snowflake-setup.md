# AWS and Snowflake setup (S3 to Snowflake)

Snowflake reads the S3 data lake through a **storage integration**: Snowflake assumes
an IAM role in my AWS account. No access keys are stored in Snowflake or in this repo.

```
Snowflake storage integration --assumes--> IAM role --read-only--> s3://<BUCKET>/raw/
```

Placeholders used below: `<BUCKET>`, `<ACCOUNT_ID>` (my AWS account), and the two
values Snowflake generates (`<SNOWFLAKE_IAM_USER_ARN>`, `<EXTERNAL_ID>`).

## 1. IAM policy `snowflake-s3-read-raw` (read-only, `raw/` only)

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "ReadRawObjects",
      "Effect": "Allow",
      "Action": ["s3:GetObject", "s3:GetObjectVersion"],
      "Resource": "arn:aws:s3:::<BUCKET>/raw/*"
    },
    {
      "Sid": "ListRawPrefix",
      "Effect": "Allow",
      "Action": ["s3:ListBucket", "s3:GetBucketLocation"],
      "Resource": "arn:aws:s3:::<BUCKET>",
      "Condition": { "StringLike": { "s3:prefix": ["raw/*"] } }
    }
  ]
}
```

No put or delete: Snowflake can read the lake but never change it.

## 2. IAM role `snowflake-s3-raw-reader`

Create the role, attach the policy above. Trust policy at this point is a placeholder
(my own account and external ID `0000`); it is replaced in step 4.

## 3. Snowflake storage integration

Run `sql/01_load.sql` (part 1). Then read the two generated values:

```sql
DESC INTEGRATION S3_RAW_INT;
-- STORAGE_AWS_IAM_USER_ARN -> <SNOWFLAKE_IAM_USER_ARN>
-- STORAGE_AWS_EXTERNAL_ID  -> <EXTERNAL_ID>
```

## 4. Trust policy on the role

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": { "AWS": "<SNOWFLAKE_IAM_USER_ARN>" },
      "Action": "sts:AssumeRole",
      "Condition": { "StringEquals": { "sts:ExternalId": "<EXTERNAL_ID>" } }
    }
  ]
}
```

The external ID stops another Snowflake account from using my role (the confused-deputy
problem). Copy both values from Snowflake, do not type them: one wrong character and
AWS answers "not authorized to perform sts:AssumeRole".

## 5. Verify

```sql
LIST @ECOMMERCE.RAW.S3_RAW_STAGE;   -- 9 CSVs + 1 manifest
```

## Gotcha: Snowflake account in an AWS opt-in region

My Snowflake trial account is hosted in AWS `eu-central-2` (Zurich), which AWS treats
as an opt-in region. Until I enabled **Europe (Zurich)** in the AWS account
(Account > AWS Regions), role assumption failed even though the trust policy was
correct. Symptom: `Error assuming AWS_ROLE ... is not authorized to perform:
sts:AssumeRole`. Cause: the region's STS endpoint was not active for my account.

## Load behaviour: ON_ERROR comparison

Tested on `order_reviews` with a column deliberately declared `INT` where the data is
text (11,243 of 99,224 rows fail):

| Option | Result |
|---|---|
| `ABORT_STATEMENT` | Statement fails with the first error. 0 rows loaded. |
| `CONTINUE` | Succeeds. 87,981 rows loaded; 11,243 silently rejected. |
| `SKIP_FILE` | Whole file skipped. 0 rows loaded. |

The pipeline uses `ABORT_STATEMENT`: a failed load is visible and safe to retry,
because `COPY INTO` skips files it has already loaded.