using Baugenossen.Vision;
using Xunit;

namespace Baugenossen.Tests
{
    public class PoseTests
    {
        private static Pose MakePose(float shoulderLeftX, float shoulderRightX, float y, float score)
        {
            var keypoints = new Keypoint[Pose.KeypointCount];
            for (int i = 0; i < keypoints.Length; i++)
            {
                keypoints[i] = new Keypoint(0f, 0f, 0f);
            }

            keypoints[(int)BodyPart.Nose] = new Keypoint((shoulderLeftX + shoulderRightX) / 2f, y - 50f, score);
            keypoints[(int)BodyPart.LeftShoulder] = new Keypoint(shoulderLeftX, y, score);
            keypoints[(int)BodyPart.RightShoulder] = new Keypoint(shoulderRightX, y, score);
            return new Pose(keypoints, new BoundingBox(0f, 0f, 10f, 10f), score);
        }

        [Fact]
        public void Unit_is_the_width_of_the_shoulders()
        {
            var pose = MakePose(400f, 300f, 200f, 0.9f);
            Assert.Equal(100f, pose.Unit(0.3f)!.Value, 3);
        }

        [Fact]
        public void Unit_is_null_without_confident_key_points()
        {
            var pose = MakePose(400f, 300f, 200f, 0.1f);
            Assert.Null(pose.Unit(0.3f));
        }

        [Fact]
        public void Selection_prefers_the_closest_person()
        {
            var far = MakePose(330f, 310f, 200f, 0.9f);
            var near = MakePose(400f, 250f, 200f, 0.9f);
            var picked = PlayerSelection.Pick(new[] { far, near }, 0.3f, 640);
            Assert.Same(near, picked);
        }

        [Fact]
        public void A_clearly_larger_person_takes_over()
        {
            var background = MakePose(330f, 305f, 200f, 0.9f);
            var player = MakePose(420f, 260f, 200f, 0.9f);
            Assert.True(PlayerSelection.ShouldSwitch(background, player, 0.3f));
        }

        [Fact]
        public void A_similar_person_does_not_take_over()
        {
            var player = MakePose(400f, 260f, 200f, 0.9f);
            var other = MakePose(420f, 250f, 200f, 0.9f);
            Assert.False(PlayerSelection.ShouldSwitch(player, other, 0.3f));
            Assert.False(PlayerSelection.ShouldSwitch(other, player, 0.3f));
        }

        [Fact]
        public void A_followed_pose_without_a_unit_gives_way()
        {
            var vague = MakePose(400f, 260f, 200f, 0.1f);
            var player = MakePose(400f, 260f, 200f, 0.9f);
            Assert.True(PlayerSelection.ShouldSwitch(vague, player, 0.3f));
            Assert.False(PlayerSelection.ShouldSwitch(player, vague, 0.3f));
        }
    }
}
