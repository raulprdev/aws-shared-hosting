const { SSMClient, SendCommandCommand, GetCommandInvocationCommand } = require('@aws-sdk/client-ssm');
const { SNSClient, PublishCommand } = require('@aws-sdk/client-sns');

const ssm = new SSMClient({ region: 'us-east-1' });
const sns = new SNSClient({ region: 'us-east-1' });

const INSTANCE_ID = process.env.INSTANCE_ID;
const MAX_AGE_SECONDS = parseInt(process.env.MAX_AGE_SECONDS || '300', 10);
const SNS_TOPIC_ARN = process.env.SNS_TOPIC_ARN;
const SITE_NAME = process.env.SITE_NAME;

exports.handler = async (event) => {
  const checkCommand = `
# Check scheduler container is running
SCHEDULER_CONTAINER=$(docker ps --format '{{.Names}}' | grep ${SITE_NAME}_scheduler | head -1)
if [ -z "$SCHEDULER_CONTAINER" ]; then
  echo "SCHEDULER_DOWN"
  exit 1
fi

# Check heartbeat file is recent
HEARTBEAT=$(docker exec "$SCHEDULER_CONTAINER" cat /tmp/scheduler-heartbeat 2>/dev/null || echo "0")
NOW=$(date +%s)
AGE=$((NOW - HEARTBEAT))

if [ "$AGE" -gt ${MAX_AGE_SECONDS} ]; then
  echo "HEARTBEAT_STALE:$AGE"
  exit 1
fi

echo "HEALTHY:$AGE"
`;

  try {
    const sendResult = await ssm.send(new SendCommandCommand({
      InstanceIds: [INSTANCE_ID],
      DocumentName: 'AWS-RunShellScript',
      Parameters: { commands: [checkCommand] }
    }));

    const commandId = sendResult.Command.CommandId;
    console.log('SSM Command ID:', commandId);

    await sleep(5000);

    const invocationResult = await ssm.send(new GetCommandInvocationCommand({
      CommandId: commandId,
      InstanceId: INSTANCE_ID
    }));

    const output = invocationResult.StandardOutputContent || '';
    const errorOutput = invocationResult.StandardErrorContent || '';
    const status = invocationResult.Status;

    console.log('Command status:', status);
    console.log('Output:', output);
    if (errorOutput) console.log('Error output:', errorOutput);

    if (status !== 'Success' || !output.includes('HEALTHY')) {
      await sendAlert(output || errorOutput || 'Unknown error');
      return { status: 'ALERT_SENT', output };
    }

    console.log('Scheduler is healthy:', output.trim());
    return { status: 'HEALTHY', output: output.trim() };

  } catch (error) {
    console.error('Error checking scheduler:', error);
    await sendAlert(`Error checking scheduler: ${error.message}`);
    return { status: 'ERROR', error: error.message };
  }
};

async function sendAlert(output) {
  const message = `The ${SITE_NAME} scheduler container appears to be down or unresponsive.

Status: ${output}

Please check and restart the scheduler before scheduled tasks run.

To fix:
1. Connect: aws ssm start-session --target ${INSTANCE_ID} --region us-east-1
2. Check: docker ps | grep ${SITE_NAME}
3. Restart: cd /mnt/ebs/${SITE_NAME} && docker-compose up -d ${SITE_NAME}_scheduler
`;

  await sns.send(new PublishCommand({
    TopicArn: SNS_TOPIC_ARN,
    Subject: `${SITE_NAME} Scheduler DOWN - Action Required`,
    Message: message
  }));

  console.log('Alert sent to SNS');
}

function sleep(ms) {
  return new Promise(resolve => setTimeout(resolve, ms));
}
