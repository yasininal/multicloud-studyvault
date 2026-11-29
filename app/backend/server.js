import express from "express";
import cors from "cors";
import crypto from "crypto";
import jwt from "jsonwebtoken";
import jwksClient from "jwks-rsa";
import { S3Client, PutObjectCommand, GetObjectCommand } from "@aws-sdk/client-s3";
import { getSignedUrl } from "@aws-sdk/s3-request-presigner";
import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { DynamoDBDocumentClient, PutCommand, ScanCommand, GetCommand } from "@aws-sdk/lib-dynamodb";

const app = express();
app.use(cors());
app.use(express.json());

const PORT = process.env.PORT || 80;
const AWS_REGION = process.env.AWS_REGION || "eu-north-1";
const S3_BUCKET = process.env.S3_BUCKET_NAME;
const DYNAMODB_TABLE = process.env.DYNAMODB_TABLE;
const ENTRA_CLIENT_ID = process.env.ENTRA_CLIENT_ID;

// AWS İstemcileri (Key Vault'tan gelen AWS_ACCESS_KEY_ID ve AWS_SECRET_ACCESS_KEY'i otomatik okur)
const s3 = new S3Client({ region: AWS_REGION });
const ddb = DynamoDBDocumentClient.from(new DynamoDBClient({ region: AWS_REGION }));

// Microsoft Entra ID JWT Doğrulama Middleware'i
const jwks = jwksClient({
  jwksUri: "https://login.microsoftonline.com/common/discovery/v2.0/keys",
});

function getSigningKey(header, callback) {
  jwks.getSigningKey(header.kid, (err, key) => {
    if (err) return callback(err);
    callback(null, key.getPublicKey());
  });
}

function authenticateToken(req, res, next) {
  const authHeader = req.headers.authorization;
  if (!authHeader?.startsWith("Bearer ")) {
    return res.status(401).json({ error: "Missing Bearer token" });
  }

  const token = authHeader.split(" ")[1];
  jwt.verify(
    token,
    getSigningKey,
    { audience: [ENTRA_CLIENT_ID, `api://${ENTRA_CLIENT_ID}`] },
    (err, decoded) => {
      if (err) {
        console.error("JWT verify error:", err.message);
        return res.status(403).json({ error: "Invalid token" });
      }
      req.user = {
        id: decoded.oid || decoded.sub,
        name: decoded.name || decoded.preferred_username || "User",
      };
      next();
    }
  );
}

// 1. Sağlık Kontrolü (Public)
app.get("/health", (req, res) => {
  res.json({ status: "ok", cloud: "Azure Container Apps", storage: "AWS S3 + DynamoDB" });
});

// 2. Kullanıcının Dosyalarını Listele (DynamoDB)
app.get("/api/files", authenticateToken, async (req, res) => {
  try {
    const result = await ddb.send(new ScanCommand({ TableName: DYNAMODB_TABLE }));
    const userFiles = (result.Items || [])
      .filter((item) => item.userId === req.user.id)
      .sort((a, b) => new Date(b.createdAt) - new Date(a.createdAt));
    res.json(userFiles);
  } catch (err) {
    console.error(err);
    res.status(500).json({ error: "Failed to list files" });
  }
});

// 3. Dosya Yükleme Linki Üret (S3 Presigned PUT URL + DynamoDB PENDING kaydı)
app.post("/api/upload-url", authenticateToken, async (req, res) => {
  try {
    const { fileName, contentType } = req.body;
    if (!fileName) return res.status(400).json({ error: "fileName is required" });

    const fileId = crypto.randomUUID();
    const s3Key = `${fileId}/${fileName}`;

    await ddb.send(
      new PutCommand({
        TableName: DYNAMODB_TABLE,
        Item: {
          fileId,
          userId: req.user.id,
          userName: req.user.name,
          fileName,
          s3Key,
          status: "PENDING",
          createdAt: new Date().toISOString(),
        },
      })
    );

    const command = new PutObjectCommand({
      Bucket: S3_BUCKET,
      Key: s3Key,
      ContentType: contentType || "application/octet-stream",
    });
    const uploadUrl = await getSignedUrl(s3, command, { expiresIn: 300 });

    res.json({ fileId, uploadUrl });
  } catch (err) {
    console.error(err);
    res.status(500).json({ error: "Failed to create upload URL" });
  }
});

// 4. Private S3 Dosyası İçin Geçici İndirme Linki Üret
app.get("/api/files/:fileId/download", authenticateToken, async (req, res) => {
  try {
    const { Item } = await ddb.send(
      new GetCommand({ TableName: DYNAMODB_TABLE, Key: { fileId: req.params.fileId } })
    );
    if (!Item || Item.userId !== req.user.id) {
      return res.status(404).json({ error: "File not found" });
    }

    const command = new GetObjectCommand({ Bucket: S3_BUCKET, Key: Item.s3Key });
    const downloadUrl = await getSignedUrl(s3, command, { expiresIn: 300 });
    res.json({ downloadUrl });
  } catch (err) {
    console.error(err);
    res.status(500).json({ error: "Failed to create download URL" });
  }
});

app.listen(PORT, () => {
  console.log(`StudyVault Backend running on port ${PORT}`);
});