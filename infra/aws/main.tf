# 1. Private S3 Bucket (Dosya Depolama)
resource "aws_s3_bucket" "uploads" {
  bucket        = "yasintahainal-studyvault-uploads-2026"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "uploads_block" {
  bucket                  = aws_s3_bucket.uploads.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_cors_configuration" "uploads_cors" {
  bucket = aws_s3_bucket.uploads.id

  cors_rule {
    allowed_headers = ["*"]
    allowed_methods = ["PUT", "GET", "HEAD"]
    allowed_origins = ["*"] # Prod'da Azure Static Web App URL'si ile kısıtlanabilir
    expose_headers  = ["ETag"]
    max_age_seconds = 3000
  }
}

# 2. DynamoDB Tablosu (On-Demand - Free Tier dostu)
resource "aws_dynamodb_table" "files" {
  name         = "StudyVaultFiles"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "fileId"

  attribute {
    name = "fileId"
    type = "S"
  }
}

# 3. Lambda Paketleme ve IAM Rolü
data "archive_file" "lambda_zip" {
  type        = "zip"
  source_file = "${path.module}/../../app/lambda/index.mjs"
  output_path = "${path.module}/lambda_function.zip"
}

resource "aws_iam_role" "lambda_role" {
  name = "studyvault-lambda-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_logs" {
  role       = aws_iam_role.lambda_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy" "lambda_dynamodb" {
  name = "studyvault-lambda-dynamodb-policy"
  role = aws_iam_role.lambda_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["dynamodb:UpdateItem"]
      Resource = aws_dynamodb_table.files.arn
    }]
  })
}

# 4. AWS Lambda Fonksiyonu
resource "aws_lambda_function" "file_processor" {
  filename         = data.archive_file.lambda_zip.output_path
  source_code_hash = data.archive_file.lambda_zip.output_base64sha256
  function_name    = "studyvault-file-processor"
  role             = aws_iam_role.lambda_role.arn
  handler          = "index.handler"
  runtime          = "nodejs20.x"

  environment {
    variables = {
      DYNAMODB_TABLE = aws_dynamodb_table.files.name
    }
  }
}

# 5. S3 -> Lambda Event Trigger
resource "aws_lambda_permission" "allow_s3" {
  statement_id  = "AllowExecutionFromS3"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.file_processor.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = aws_s3_bucket.uploads.arn
}

resource "aws_s3_bucket_notification" "bucket_notification" {
  bucket = aws_s3_bucket.uploads.id

  lambda_function {
    lambda_function_arn = aws_lambda_function.file_processor.arn
    events              = ["s3:ObjectCreated:*"]
  }

  depends_on = [aws_lambda_permission.allow_s3]
}

# 6. Azure Backend için Kısıtlı IAM Kullanıcısı (Multi-Cloud Köprüsü)
resource "aws_iam_user" "azure_backend" {
  name = "studyvault-azure-backend"
}

resource "aws_iam_user_policy" "azure_backend_policy" {
  name = "studyvault-azure-backend-policy"
  user = aws_iam_user.azure_backend.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:PutObject", "s3:GetObject", "s3:DeleteObject"]
        Resource = "${aws_s3_bucket.uploads.arn}/*"
      },
      {
        Effect   = "Allow"
        Action   = ["dynamodb:PutItem", "dynamodb:GetItem", "dynamodb:Scan", "dynamodb:DeleteItem"]
        Resource = aws_dynamodb_table.files.arn
      }
    ]
  })
}

resource "aws_iam_access_key" "azure_backend_key" {
  user = aws_iam_user.azure_backend.name
}