import { DynamoDBClient } from "@aws-sdk/client-dynamodb";
import { DynamoDBDocumentClient, UpdateCommand } from "@aws-sdk/lib-dynamodb";

const client = new DynamoDBClient({});
const docClient = DynamoDBDocumentClient.from(client);

export const handler = async (event) => {
  const tableName = process.env.DYNAMODB_TABLE;

  for (const record of event.Records) {
    const s3Key = decodeURIComponent(record.s3.object.key.replace(/\+/g, " "));
    const fileSize = record.s3.object.size;

    // S3 key formatı: "<fileId>/<filename>" olacak
    const fileId = s3Key.split("/")[0];

    console.log(`Processing fileId: ${fileId}, key: ${s3Key}, size: ${fileSize}`);

    await docClient.send(
      new UpdateCommand({
        TableName: tableName,
        Key: { fileId },
        UpdateExpression: "SET #st = :status, fileSize = :size, processedAt = :time",
        ExpressionAttributeNames: { "#st": "status" },
        ExpressionAttributeValues: {
          ":status": "PROCESSED",
          ":size": fileSize,
          ":time": new Date().toISOString(),
        },
      })
    );
  }

  return { statusCode: 200, body: "Processed" };
};